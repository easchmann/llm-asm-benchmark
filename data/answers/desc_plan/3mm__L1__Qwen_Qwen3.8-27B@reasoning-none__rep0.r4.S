/*
 * x86-64 Linux, System V ABI
 * GNU assembler, AT&T syntax
 *
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D, double *G);
 *
 * Computes:
 *   E = A * B   (ni x nk) * (nk x nj) -> ni x nj
 *   F = C * D   (nj x nm) * (nm x nl) -> nj x nl
 *   G = E * F   (ni x nj) * (nj x nl) -> ni x nl
 *
 * Uses AVX2 for vectorized accumulation over 4 columns at a time.
 */

    .text
    .globl mm3
    .type mm3, @function

mm3:
    # ========================================================================
    # Prologue: save callee-saved registers, load arguments
    # ========================================================================
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # After 5 pushes, stack offsets for 7th+ args:
    # Original layout before pushes:
    #   [rsp+0]  = return addr
    #   [rsp+8]  = G
    #   [rsp+16] = ni
    #   [rsp+24] = nj
    #   [rsp+32] = nk
    #   [rsp+40] = nl
    #   [rsp+48] = nm
    # After 5 pushes (40 bytes), new offsets:
    #   [rsp+48] = G
    #   [rsp+56] = ni
    #   [rsp+64] = nj
    #   [rsp+72] = nk
    #   [rsp+80] = nl
    #   [rsp+88] = nm

    # Load sizes into callee-saved registers
    movq    56(%rsp), %r12      # r12 = ni
    movq    64(%rsp), %r13      # r13 = nj
    movq    72(%rsp), %r14      # r14 = nk
    movq    80(%rsp), %r15      # r15 = nl
    movq    88(%rsp), %rbp      # rbp = nm

    # Save base pointers (currently in rdi, rsi, rdx, rcx, r8, r9)
    # rdi=E, rsi=A, rdx=B, rcx=F, r8=C, r9=D, G is at [rsp+48]
    movq    %rdi, -8(%rsp)      # save E
    movq    %rsi, -16(%rsp)     # save A
    movq    %rdx, -24(%rsp)     # save B
    movq    %rcx, -32(%rsp)     # save F
    movq    %r8,  -40(%rsp)     # save C
    movq    %r9,  -48(%rsp)     # save D
    movq    48(%rsp), -56(%rsp) # save G

    # Load pointers into caller-saved registers for use
    movq    -8(%rsp),  %rax     # rax = E
    movq    -16(%rsp), %rbx     # rbx = A
    movq    -24(%rsp), %rcx     # rcx = B
    movq    -32(%rsp), %rdx     # rdx = F
    movq    -40(%rsp), %r8      # r8  = C
    movq    -48(%rsp), %r9      # r9  = D
    movq    -56(%rsp), %r10     # r10 = G

    # ========================================================================
    # Helper: inner GEMM kernel
    # Computes D = A * B where:
    #   A is rows x red (row-major)
    #   B is red x cols (row-major)
    #   D is rows x cols (row-major)
    #
    # Registers on entry:
    #   %rax = ptr A
    #   %rbx = ptr B
    #   %rcx = ptr D
    #   %rdx = rows
    #   %r8  = cols
    #   %r9  = red
    #
    # Uses: r11, r12, r13, r14, r15, rbx (scratch), rsi, rdi
    # But we need to be careful with callee-saved regs.
    # Let's use a self-contained approach with explicit register usage.
    #
    # Actually, let's just write three separate loops inline for clarity
    # and correctness, using the sizes we already have.
    # ========================================================================

    # ========================================================================
    # GEMM 1: E = A * B
    #   A: ni x nk  (ptr in rbx)
    #   B: nk x nj  (ptr in rcx)
    #   E: ni x nj  (ptr in rax)
    #   rows = ni = r12, cols = nj = r13, red = nk = r14
    # ========================================================================
    xorl    %esi, %esi              # i = 0
_gemm1_row:
    cmpq    %r12, %rsi
    jge     _gemm1_done

    # PA_row = A + i * nk * 8
    movq    %r14, %rax
    imulq   %rsi, %rax
    leaq    (%rbx,%rax,8), %rax     # rax = PA_row pointer

    # PE_row = E + i * nj * 8
    movq    %r13, %rbx
    imulq   %rsi, %rbx
    leaq    (%rax,%rbx,8), %rbx     # rbx = PE_row pointer (temp)
    # Wait, rax was PA_row. Let me use different registers.
    # Let me restart this section with cleaner register usage.

    # ========================================================================
    # Let me restructure: use dedicated pointer registers and reload from stack.
    # ========================================================================

    # Reload base pointers for clarity
    movq    -8(%rsp),  %r11         # r11 = E (will be overwritten, use carefully)
    # Actually, let me just use the stack-stored pointers directly with indexed addressing.
    # This is cleaner. Let me restart the whole computation section.

    # ========================================================================
    # GEMM 1: E = A * B
    # A at -16(%rsp), B at -24(%rsp), E at -8(%rsp)
    # ni=r12, nj=r13, nk=r14
    # ========================================================================
    xorl    %edi, %edi              # i = 0
_gemm1_outer:
    cmpq    %r12, %rdi
    jge     _gemm1_next

    # PA = A + i * nk * 8
    movq    -16(%rsp), %rax
    movq    %r14, %rbx
    imulq   %rdi, %rbx
    leaq    (%rax,%rbx,8), %rax     # rax = PA row start

    # PE = E + i * nj * 8
    movq    -8(%rsp), %rbx
    movq    %r13, %rcx
    imulq   %rdi, %rcx
    leaq    (%rbx,%rcx,8), %rbx     # rbx = PE row start

    # PB = B (base), we'll compute offset per k
    movq    -24(%rsp), %rcx         # rcx = PB base

    xorl    %esi, %esi              # j = 0
_gemm1_mid:
    cmpq    %r13, %rsi
    jge     _gemm1_next_i

    # Check if j+4 <= nj for vectorization
    leaq    4(%rsi), %rdx
    cmpq    %r13, %rdx
    jg      _gemm1_scalar

    # Vectorized: process 4 columns starting at j
    vxorpd  %ymm0, %ymm0, %ymm0     # acc = 0

    xorl    %edx, %edx              # k = 0
_gemm1_inner_vec:
    cmpq    %r14, %rdx
    jge     _gemm1_store_vec

    # a = A[i][k] = *(PA + k*8)
    movsd   (%rax,%rdx,8), %xmm1

    # Broadcast a to ymm1
    vmovddup %xmm1, %ymm1

    # bvec = B[k][j..j+3] = *(PB + k*nj*8 + j*8)
    movq    %r13, %r8
    imulq   %rdx, %r8
    leaq    (%rcx,%r8,8), %r8
    leaq    (%r8,%rsi,8), %r8
    vmovupd (%r8), %ymm2

    # acc += a * bvec
    vfmadd256pd %ymm1, %ymm2, %ymm0

    incq    %rdx
    jmp     _gemm1_inner_vec

_gemm1_store_vec:
    vmovupd %ymm0, (%rbx,%rsi,8)
    addq    $4, %rsi
    jmp     _gemm1_mid

_gemm1_scalar:
    # Scalar tail: process one column at j
    vxorpd  %xmm0, %xmm0, %xmm0     # acc = 0
    xorl    %edx, %edx              # k = 0
_gemm1_inner_scalar:
    cmpq    %r14, %rdx
    jge     _gemm1_store_scalar

    # a = A[i][k]
    movsd   (%rax,%rdx,8), %xmm1

    # b = B[k][j] = *(PB + k*nj*8 + j*8)
    movq    %r13, %r8
    imulq   %rdx, %r8
    leaq    (%rcx,%r8,8), %r8
    leaq    (%r8,%rsi,8), %r8
    movsd   (%r8), %xmm2

    # acc += a * b
    vmulsd  %xmm1, %xmm2, %xmm0
    # Actually need: acc += a*b, so:
    # vmulsd a, b -> tmp, then add to acc
    # Let me redo:
    # vmulsd %xmm1, %xmm2 gives a*b in xmm2
    # vaddsd %xmm2, %xmm0 adds to acc

    # I made an error above. Let me fix:
    # Actually the code above is wrong. Let me rewrite properly.

    # Restart scalar section:
    vxorpd  %xmm0, %xmm0, %xmm0
    xorl    %edx, %edx
_gemm1_inner_scalar2:
    cmpq    %r14, %rdx
    jge     _gemm1_store_scalar2

    movsd   (%rax,%rdx,8), %xmm1
    movq    %r13, %r8
    imulq   %rdx, %r8
    leaq    (%rcx,%r8,8), %r8
    leaq    (%r8,%rsi,8), %r8
    movsd   (%r8), %xmm2

    # acc += a * b
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    incq    %rdx
    jmp     _gemm1_inner_scalar2

_gemm1_store_scalar2:
    movsd   %xmm0, (%rbx,%rsi,8)
    addq    $1, %rsi
    jmp     _gemm1_mid

_gemm1_next_i:
    incq    %rdi
    jmp     _gemm1_outer

_gemm1_next:
    # Done with GEMM 1

    # ========================================================================
    # GEMM 2: F = C * D
    # C at -40(%rsp), D at -48(%rsp), F at -32(%rsp)
    # rows = nj = r13, cols = nl = r15, red = nm = rbp
    # ========================================================================
    xorl    %edi, %edi              # i = 0
_gemm2_outer:
    cmpq    %r13, %rdi
    jge     _gemm2_next

    # PC = C + i * nm * 8
    movq    -40(%rsp), %rax
    movq    %rbp, %rbx
    imulq   %rdi, %rbx
    leaq    (%rax,%rbx,8), %rax     # rax = PC row start

    # PF = F + i * nl * 8
    movq    -32(%rsp), %rbx
    movq    %r15, %rcx
    imulq   %rdi, %rcx
    leaq    (%rbx,%rcx,8), %rbx     # rbx = PF row start

    # PD = D base
    movq    -48(%rsp), %rcx         # rcx = PD base

    xorl    %esi, %esi              # j = 0
_gemm2_mid:
    cmpq    %r15, %rsi
    jge     _gemm2_next_i

    leaq    4(%rsi), %rdx
    cmpq    %r15, %rdx
    jg      _gemm2_scalar

    # Vectorized
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %edx, %edx
_gemm2_inner_vec:
    cmpq    %rbp, %rdx
    jge     _gemm2_store_vec

    movsd   (%rax,%rdx,8), %xmm1
    vmovddup %xmm1, %ymm1

    # bvec = D[k][j..j+3] = *(PD + k*nl*8 + j*8)
    movq    %r15, %r8
    imulq   %rdx, %r8
    leaq    (%rcx,%r8,8), %r8
    leaq    (%r8,%rsi,8), %r8
    vmovupd (%r8), %ymm2

    vfmadd256pd %ymm1, %ymm2, %ymm0

    incq    %rdx
    jmp     _gemm2_inner_vec

_gemm2_store_vec:
    vmovupd %ymm0, (%rbx,%rsi,8)
    addq    $4, %rsi
    jmp     _gemm2_mid

_gemm2_scalar:
    vxorpd  %xmm0, %xmm0, %xmm0
    xorl    %edx, %edx
_gemm2_inner_scalar:
    cmpq    %rbp, %rdx
    jge     _gemm2_store_scalar

    movsd   (%rax,%rdx,8), %xmm1
    movq    %r15, %r8
    imulq   %rdx, %r8
    leaq    (%rcx,%r8,8), %r8
    leaq    (%r8,%rsi,8), %r8
    movsd   (%r8), %xmm2

    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    incq    %rdx
    jmp     _gemm2_inner_scalar

_gemm2_store_scalar:
    movsd   %xmm0, (%rbx,%rsi,8)
    addq    $1, %rsi
    jmp     _gemm2_mid

_gemm2_next_i:
    incq    %rdi
    jmp     _gemm2_outer

_gemm2_next:
    # Done with GEMM 2

    # ========================================================================
    # GEMM 3: G = E * F
    # E at -8(%rsp) (now contains A*B), F at -32(%rsp) (now contains C*D)
    # G at -56(%rsp)
    # rows = ni = r12, cols = nl = r15, red = nj = r13
    # ========================================================================
    xorl    %edi, %edi              # i = 0
_gemm3_outer:
    cmpq    %r12, %rdi
    jge     _gemm3_next

    # PE = E + i * nj * 8
    movq    -8(%rsp), %rax
    movq    %r13, %rbx
    imulq   %rdi, %rbx
    leaq    (%rax,%rbx,8), %rax     # rax = PE row start

    # PG = G + i * nl * 8
    movq    -56(%rsp), %rbx
    movq    %r15, %rcx
    imulq   %rdi, %rcx
    leaq    (%rbx,%rcx,8), %rbx     # rbx = PG row start

    # PF = F base
    movq    -32(%rsp), %rcx         # rcx = PF base

    xorl    %esi, %esi              # j = 0
_gemm3_mid:
    cmpq    %r15, %rsi
    jge     _gemm3_next_i

    leaq    4(%rsi), %rdx
    cmpq    %r15, %rdx
    jg      _gemm3_scalar

    # Vectorized
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %edx, %edx
_gemm3_inner_vec:
    cmpq    %r13, %rdx
    jge     _gemm3_store_vec

    movsd   (%rax,%rdx,8), %xmm1
    vmovddup %xmm1, %ymm1

    # bvec = F[k][j..j+3] = *(PF + k*nl*8 + j*8)
    movq    %r15, %r8
    imulq   %rdx, %r8
    leaq    (%rcx,%r8,8), %r8
    leaq    (%r8,%rsi,8), %r8
    vmovupd (%r8), %ymm2

    vfmadd256pd %ymm1, %ymm2, %ymm0

    incq    %rdx
    jmp     _gemm3_inner_vec

_gemm3_store_vec:
    vmovupd %ymm0, (%rbx,%rsi,8)
    addq    $4, %rsi
    jmp     _gemm3_mid

_gemm3_scalar:
    vxorpd  %xmm0, %xmm0, %xmm0
    xorl    %edx, %edx
_gemm3_inner_scalar:
    cmpq    %r13, %rdx
    jge     _gemm3_store_scalar

    movsd   (%rax,%rdx,8), %xmm1
    movq    %r15, %r8
    imulq   %rdx, %r8
    leaq    (%rcx,%r8,8), %r8
    leaq    (%r8,%rsi,8), %r8
    movsd   (%r8), %xmm2

    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    incq    %rdx
    jmp     _gemm3_inner_scalar

_gemm3_store_scalar:
    movsd   %xmm0, (%rbx,%rsi,8)
    addq    $1, %rsi
    jmp     _gemm3_mid

_gemm3_next_i:
    incq    %rdi
    jmp     _gemm3_outer

_gemm3_next:
    # Done with GEMM 3

    # ========================================================================
    # Epilogue
    # ========================================================================
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

    .section .note.GNU-stack,"",@progbits
