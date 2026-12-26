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
 */

    .text
    .globl mm3
    .type mm3, @function

mm3:
    # ---------- Prologue ----------
    # On entry (System V AMD64 ABI):
    #   rdi = E, rsi = A, rdx = B, rcx = F, r8 = C, r9 = D
    #   [rsp+8]  = G
    #   [rsp+16] = ni
    #   [rsp+24] = nj
    #   [rsp+32] = nk
    #   [rsp+40] = nl
    #   [rsp+48] = nm

    # Save callee-saved registers we will use
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    # After these 5 pushes, rsp has moved down by 40 bytes.
    # Original [rsp+X] is now at [rsp+X+40]

    # Load sizes into dedicated registers
    # r8  = ni (from original [rsp+16] -> now [rsp+56])
    # r9  = nj (from original [rsp+24] -> now [rsp+64])
    # r10 = nk (from original [rsp+32] -> now [rsp+72])
    # r11 = nl (from original [rsp+40] -> now [rsp+80])
    # rax = nm (from original [rsp+48] -> now [rsp+88])
    # r12 = E (from rdi)
    # r13 = A (from rsi)
    # r14 = B (from rdx)
    # r15 = F (from rcx)
    # rbx = C (from r8)
    # rcx = D (from r9)
    # rdx = G (from [rsp+48] -> now [rsp+88]) ... wait, G was at [rsp+8] originally

    # Let me re-map carefully:
    # Original stack layout (before any push):
    #   [rsp+0]  = return address
    #   [rsp+8]  = G
    #   [rsp+16] = ni
    #   [rsp+24] = nj
    #   [rsp+32] = nk
    #   [rsp+40] = nl
    #   [rsp+48] = nm

    # After 5 pushes (40 bytes), new rsp = old rsp - 40
    # So original [rsp+X] is now at [new_rsp + X + 40]
    # G  = [new_rsp + 8 + 40]  = [rsp+48]
    # ni = [new_rsp + 16 + 40] = [rsp+56]
    # nj = [new_rsp + 24 + 40] = [rsp+64]
    # nk = [new_rsp + 32 + 40] = [rsp+72]
    # nl = [new_rsp + 40 + 40] = [rsp+80]
    # nm = [new_rsp + 48 + 40] = [rsp+88]

    movq 56(%rsp), %r8    # ni
    movq 64(%rsp), %r9    # nj
    movq 72(%rsp), %r10   # nk
    movq 80(%rsp), %r11   # nl
    movq 88(%rsp), %rax   # nm

    # Save base pointers to caller-saved registers (we're free to use them)
    movq %rdi, %r12   # r12 = E
    movq %rsi, %r13   # r13 = A
    movq %rdx, %rbx   # rbx = B
    movq %rcx, %r14   # r14 = F
    movq %r8,  %r15   # r15 = C  (note: r8 was just loaded with ni, so we need original r8)
    # Wait! I just overwrote r8 with ni. But original r8 = C.
    # I need to save C before overwriting r8. Let me fix this.

    # Let me redo the prologue more carefully.

    # Actually, let me start over with a clean prologue.

    # I'll pop what I pushed and start fresh.
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp

    # Now let's do it properly.
    # Save all 7 pointer arguments to the stack in a local area.
    # We'll create a local frame for the pointers and sizes.

    # Sub-stack pointer adjustment for local variables
    # We need to save: E, A, B, F, C, D, G (7 pointers = 56 bytes)
    # And sizes: ni, nj, nk, nl, nm (5 longs = 40 bytes)
    # Total: 96 bytes. Let's allocate this.

    movq %rsp, %rbp
    subq $96, %rsp

    # Save pointers from registers to local frame
    # [rbp-8]  = E
    # [rbp-16] = A
    # [rbp-24] = B
    # [rbp-32] = F
    # [rbp-40] = C
    # [rbp-48] = D
    # [rbp-56] = G
    # [rbp-64] = ni
    # [rbp-72] = nj
    # [rbp-80] = nk
    # [rbp-88] = nl
    # [rbp-96] = nm

    movq %rdi, -8(%rbp)   # E
    movq %rsi, -16(%rbp)  # A
    movq %rdx, -24(%rbp)  # B
    movq %rcx, -32(%rbp)  # F
    movq %r8,  -40(%rbp)  # C
    movq %r9,  -48(%rbp)  # D
    movq 16(%rbp-8), -56(%rbp)  # G = [rsp+8] at entry, which is now [rbp+8+8] since rbp=rsp
    # Wait, this is getting complicated. Let me just load G directly.
    # At entry, G was at [rsp+8]. Now rbp = original rsp, so G = [rbp+8].
    movq 8(%rbp), -56(%rbp)   # G

    # Sizes were at [rsp+16], [rsp+24], [rsp+32], [rsp+40], [rsp+48] at entry
    # Now they are at [rbp+16], [rbp+24], [rbp+32], [rbp+40], [rbp+48]
    movq 16(%rbp), -64(%rbp)  # ni
    movq 24(%rbp), -72(%rbp)  # nj
    movq 32(%rbp), -80(%rbp)  # nk
    movq 40(%rbp), -88(%rbp)  # nl
    movq 48(%rbp), -96(%rbp)  # nm

    # Now load sizes into registers for convenience
    movq -64(%rbp), %r8    # ni
    movq -72(%rbp), %r9    # nj
    movq -80(%rbp), %r10   # nk
    movq -88(%rbp), %r11   # nl
    movq -96(%rbp), %rax   # nm

    # Load base pointers into registers
    movq -8(%rbp),  %r12   # E
    movq -16(%rbp), %r13   # A
    movq -24(%rbp), %rbx   # B
    movq -32(%rbp), %r14   # F
    movq -40(%rbp), %r15   # C
    movq -48(%rbp), %rcx   # D
    movq -56(%rbp), %rdx   # G

    # Now:
    # r8 = ni, r9 = nj, r10 = nk, r11 = nl, rax = nm
    # r12 = E, r13 = A, rbx = B, r14 = F, r15 = C, rcx = D, rdx = G

    # ---------- GEMM 1: E = A * B ----------
    # E[i][j] = sum_k A[i][k] * B[k][j]
    # rows = ni(r8), cols = nj(r9), red = nk(r10)
    # A: r13, B: rbx, E: r12

    xorl %ecx, %ecx   # i = 0
_mm3_gemm1_outer:
    cmpq %r8, %rcx
    jge _mm3_gemm1_end

    # PA_row = A + i*nk*8
    # PE_row = E + i*nj*8
    movq %r10, %rax
    imulq %rcx, %rax
    leaq (%r13,%rax,8), %r14   # r14 = PA_row (temp, will reuse)

    movq %r9, %rax
    imulq %rcx, %rax
    leaq (%r12,%rax,8), %r15   # r15 = PE_row (temp)

    xorl %edx, %edx   # j = 0
_mm3_gemm1_mid:
    cmpq %r9, %rdx
    jge _mm3_gemm1_next_i

    # Check if we can do 4-wide
    leaq 4(%rdx), %rax
    cmpq %r9, %rax
    jg _mm3_gemm1_scalar_tail

    # Vectorized: process columns rdx to rdx+3
    vxorpd %ymm0, %ymm0, %ymm0   # acc = 0
    xorl %esi, %esi   # k = 0
_mm3_gemm1_inner:
    cmpq %r10, %rsi
    jge _mm3_gemm1_store_vec

    # a = A[i][k] = *(PA_row + k*8)
    movsd (%r14,%rsi,8), %xmm1   # load scalar a
    # Broadcast a to ymm: duplicate to both 128-bit halves
    vmovddup %xmm1, %ymm1

    # bvec = B[k][j0..j0+3] = *(B + k*nj*8 + j*8)
    movq %r9, %rax
    imulq %rsi, %rax
    leaq (%rbx,%rax,8), %rax
    leaq (%rax,%rdx,8), %rax
    vmovupd (%rax), %ymm2

    # acc += a * bvec
    vfmadd256pd %ymm2, %ymm1, %ymm0
    incq %rsi
    jmp _mm3_gemm1_inner
_mm3_gemm1_store_vec:
    vmovupd %ymm0, (%r15,%rdx,8)
    addq $4, %rdx
    jmp _mm3_gemm1_mid

_mm3_gemm1_scalar_tail:
    # Scalar: process one column at a time
    vxorpd %xmm1, %xmm1, %xmm1   # acc = 0
    xorl %esi, %esi   # k = 0
_mm3_gemm1_inner_scalar:
    cmpq %r10, %rsi
    jge _mm3_gemm1_store_scalar
    movsd (%r14,%rsi,8), %xmm3   # a
    movq %r9, %rax
    imulq %rsi, %rax
    leaq (%rbx,%rax,8), %rax
    leaq (%rax,%rdx,8), %rax
    movsd (%rax), %xmm4          # b
    vmulsd %xmm4, %xmm3, %xmm3   # a*b
    vaddsd %xmm3, %xmm1, %xmm1   # acc += a*b
    incq %rsi
    jmp _mm3_gemm1_inner_scalar
_mm3_gemm1_store_scalar:
    movsd %xmm1, (%r15,%rdx,8)
    incq %rdx
    jmp _mm3_gemm1_mid

_mm3_gemm1_next_i:
    incq %rcx
    jmp _mm3_gemm1_outer
_mm3_gemm1_end:

    # ---------- GEMM 2: F = C * D ----------
    # F[i][j] = sum_k C[i][k] * D[k][j]
    # rows = nj(r9), cols = nl(r11), red = nm(rax)
    # C: r15, D: rcx, F: r14

    xorl %ecx, %ecx   # i = 0
_mm3_gemm2_outer:
    cmpq %r9, %rcx
    jge _mm3_gemm2_end

    # PC_row = C + i*nm*8
    # PF_row = F + i*nl*8
    movq %rax, %r10
    imulq %rcx, %r10
    leaq (%r15,%r10,8), %r10   # r10 = PC_row

    movq %r11, %r12
    imulq %rcx, %r12
    leaq (%r14,%r12,8), %r12   # r12 = PF_row

    xorl %edx, %edx   # j = 0
_mm3_gemm2_mid:
    cmpq %r11, %rdx
    jge _mm3_gemm2_next_i

    leaq 4(%rdx), %rax
    cmpq %r11, %rax
    jg _mm3_gemm2_scalar_tail

    vxorpd %ymm0, %ymm0, %ymm0   # acc = 0
    xorl %esi, %esi   # k = 0
_mm3_gemm2_inner:
    cmpq %rax, %rsi
    jge _mm3_gemm2_store_vec

    movsd (%r10,%rsi,8), %xmm1   # a = C[i][k]
    vmovddup %xmm1, %ymm1

    # bvec = D[k][j0..j0+3] = *(D + k*nl*8 + j*8)
    movq %r11, %r13
    imulq %rsi, %r13
    leaq (%rcx,%r13,8), %r13
    leaq (%r13,%rdx,8), %r13
    vmovupd (%r13), %ymm2

    vfmadd256pd %ymm2, %ymm1, %ymm0
    incq %rsi
    jmp _mm3_gemm2_inner
_mm3_gemm2_store_vec:
    vmovupd %ymm0, (%r12,%rdx,8)
    addq $4, %rdx
    jmp _mm3_gemm2_mid

_mm3_gemm2_scalar_tail:
    vxorpd %xmm1, %xmm1, %xmm1   # acc = 0
    xorl %esi, %esi   # k = 0
_mm3_gemm2_inner_scalar:
    cmpq %rax, %rsi
    jge _mm3_gemm2_store_scalar
    movsd (%r10,%rsi,8), %xmm3   # a = C[i][k]
    movq %r11, %r13
    imulq %rsi, %r13
    leaq (%rcx,%r13,8), %r13
    leaq (%r13,%rdx,8), %r13
    movsd (%r13), %xmm4          # b = D[k][j]
    vmulsd %xmm4, %xmm3, %xmm3   # a*b
    vaddsd %xmm3, %xmm1, %xmm1   # acc += a*b
    incq %rsi
    jmp _mm3_gemm2_inner_scalar
_mm3_gemm2_store_scalar:
    movsd %xmm1, (%r12,%rdx,8)
    incq %rdx
    jmp _mm3_gemm2_mid

_mm3_gemm2_next_i:
    incq %rcx
    jmp _mm3_gemm2_outer
_mm3_gemm2_end:

    # ---------- GEMM 3: G = E * F ----------
    # G[i][j] = sum_k E[i][k] * F[k][j]
    # rows = ni(r8), cols = nl(r11), red = nj(r9)
    # E: r12, F: r14, G: rdx

    xorl %ecx, %ecx   # i = 0
_mm3_gemm3_outer:
    cmpq %r8, %rcx
    jge _mm3_gemm3_end

    # PE_row = E + i*nj*8
    # PG_row = G + i*nl*8
    movq %r9, %rax
    imulq %rcx, %rax
    leaq (%r12,%rax,8), %rax   # rax = PE_row

    movq %r11, %r10
    imulq %rcx, %r10
    leaq (%rdx,%r10,8), %r10   # r10 = PG_row

    xorl %edx, %edx   # j = 0
_mm3_gemm3_mid:
    cmpq %r11, %rdx
    jge _mm3_gemm3_next_i

    leaq 4(%rdx), %r13
    cmpq %r11, %r13
    jg _mm3_gemm3_scalar_tail

    vxorpd %ymm0, %ymm0, %ymm0   # acc = 0
    xorl %esi, %esi   # k = 0
_mm3_gemm3_inner:
    cmpq %r9, %rsi
    jge _mm3_gemm3_store_vec

    movsd (%rax,%rsi,8), %xmm1   # a = E[i][k]
    vmovddup %xmm1, %ymm1

    # bvec = F[k][j0..j0+3] = *(F + k*nl*8 + j*8)
    # F base is r14
    movq %r11, %r14
    imulq %rsi, %r14
    leaq (%r14,%r14,8), %r14   # Wait, this is wrong. r14 was F base, but I'm using it for computation.
    # Let me reload F base. It's at -32(%rbp).
    # Let me use a different register for F base in the inner loop.

    # Let me reload F base properly.
    movq -32(%rbp), %r14   # r14 = F base
    movq %r11, %r15
    imulq %rsi, %r15
    leaq (%r14,%r15,8), %r15
    leaq (%r15,%rdx,8), %r15
    vmovupd (%r15), %ymm2

    vfmadd256pd %ymm2, %ymm1, %ymm0
    incq %rsi
    jmp _mm3_gemm3_inner
_mm3_gemm3_store_vec:
    vmovupd %ymm0, (%r10,%rdx,8)
    addq $4, %rdx
    jmp _mm3_gemm3_mid

_mm3_gemm3_scalar_tail:
    vxorpd %xmm1, %xmm1, %xmm1   # acc = 0
    xorl %esi, %esi   # k = 0
_mm3_gemm3_inner_scalar:
    cmpq %r9, %rsi
    jge _mm3_gemm3_store_scalar
    movsd (%rax,%rsi,8), %xmm3   # a = E[i][k]
    # F base is at -32(%rbp)
    movq -32(%rbp), %r14   # r14 = F base
    movq %r11, %r15
    imulq %rsi, %r15
    leaq (%r14,%r15,8), %r15
    leaq (%r15,%rdx,8), %r15
    movsd (%r15), %xmm4          # b = F[k][j]
    vmulsd %xmm4, %xmm3, %xmm3   # a*b
    vaddsd %xmm3, %xmm1, %xmm1   # acc += a*b
    incq %rsi
    jmp _mm3_gemm3_inner_scalar
_mm3_gemm3_store_scalar:
    movsd %xmm1, (%r10,%rdx,8)
    incq %rdx
    jmp _mm3_gemm3_mid

_mm3_gemm3_next_i:
    incq %rcx
    jmp _mm3_gemm3_outer
_mm3_gemm3_end:

    # ---------- Epilogue ----------
    movq %rbp, %rsp
    popq %rbp
    popq %r12
    popq %r13
    popq %r14
    popq %r15
    ret

    .section .note.GNU-stack,"",@progbits
