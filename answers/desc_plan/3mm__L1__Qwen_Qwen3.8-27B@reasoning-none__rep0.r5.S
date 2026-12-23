    .text
    .globl mm3
    .type mm3, @function

mm3:
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11

    # Original arguments (before pushes):
    # rdi=E, rsi=A, rdx=B, rcx=F, r8=C, r9=D
    # [orig_rsp+8]=G, [orig_rsp+16]=ni, [orig_rsp+24]=nj, [orig_rsp+32]=nk, [orig_rsp+40]=nl, [orig_rsp+48]=nm
    # After 7 pushes (56 bytes), orig_rsp = rsp + 56

    movq    64(%rsp), %r12      # ni
    movq    72(%rsp), %r13      # nj
    movq    80(%rsp), %r14      # nk
    movq    88(%rsp), %r15      # nl
    movq    96(%rsp), %rbp      # nm
    movq    56(%rsp), %r10      # G

    # Save base pointers from registers to stack
    movq    %rdi, 0(%rsp)       # E
    movq    %rsi, 8(%rsp)       # A
    movq    %rdx, 16(%rsp)      # B
    movq    %rcx, 24(%rsp)      # F
    movq    %r8,  32(%rsp)      # C
    movq    %r9,  40(%rsp)      # D

    # ========================================================================
    # GEMM 1: E = A * B
    # A: ni x nk (ptr at 8(%rsp)), B: nk x nj (ptr at 16(%rsp)), E: ni x nj (ptr at 0(%rsp))
    # rows=ni=r12, cols=nj=r13, red=nk=r14
    # ========================================================================
    xorl    %edi, %edi
_gemm1_outer:
    cmpq    %r12, %rdi
    jge     _gemm1_done

    # PA_row = A + i * nk * 8
    movq    8(%rsp), %rax
    movq    %r14, %rbx
    imulq   %rdi, %rbx
    leaq    (%rax,%rbx,8), %rax

    # PE_row = E + i * nj * 8
    movq    0(%rsp), %rbx
    movq    %r13, %rcx
    imulq   %rdi, %rcx
    leaq    (%rbx,%rcx,8), %rbx

    # PB base
    movq    16(%rsp), %rcx

    xorl    %esi, %esi
_gemm1_mid:
    cmpq    %r13, %rsi
    jge     _gemm1_next_i

    # Check if we can do 4-wide vector
    leaq    4(%rsi), %rdx
    cmpq    %r13, %rdx
    jg      _gemm1_scalar_tail

    # Vectorized inner loop over k
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %edx, %edx
_gemm1_inner_vec:
    cmpq    %r14, %rdx
    jge     _gemm1_store_vec

    # a = A[i][k]
    movsd   (%rax,%rdx,8), %xmm1
    # Broadcast to ymm: vmovddup broadcasts the low double of xmm to all 4 lanes
    vmovddup %xmm1, %ymm1

    # bvec = B[k][j..j+3] = B + k*nj*8 + j*8
    movq    %r13, %r8
    imulq   %rdx, %r8
    leaq    (%rcx,%r8,8), %r8
    leaq    (%r8,%rsi,8), %r8
    vmovupd (%r8), %ymm2

    # acc += a * bvec
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    incq    %rdx
    jmp     _gemm1_inner_vec

_gemm1_store_vec:
    vmovupd %ymm0, (%rbx,%rsi,8)
    addq    $4, %rsi
    jmp     _gemm1_mid

_gemm1_scalar_tail:
    # Scalar tail: process remaining columns one at a time
    vxorpd  %xmm0, %xmm0, %xmm0
    xorl    %edx, %edx
_gemm1_inner_scalar:
    cmpq    %r14, %rdx
    jge     _gemm1_store_scalar

    movsd   (%rax,%rdx,8), %xmm1
    movq    %r13, %r8
    imulq   %rdx, %r8
    leaq    (%rcx,%r8,8), %r8
    leaq    (%r8,%rsi,8), %r8
    movsd   (%r8), %xmm2

    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    incq    %rdx
    jmp     _gemm1_inner_scalar

_gemm1_store_scalar:
    movsd   %xmm0, (%rbx,%rsi,8)
    addq    $1, %rsi
    jmp     _gemm1_mid

_gemm1_next_i:
    incq    %rdi
    jmp     _gemm1_outer

_gemm1_done:
    # ========================================================================
    # GEMM 2: F = C * D
    # C: nj x nm (ptr at 32(%rsp)), D: nm x nl (ptr at 40(%rsp)), F: nj x nl (ptr at 24(%rsp))
    # rows=nj=r13, cols=nl=r15, red=nm=rbp
    # ========================================================================
    xorl    %edi, %edi
_gemm2_outer:
    cmpq    %r13, %rdi
    jge     _gemm2_done

    # PC_row = C + i * nm * 8
    movq    32(%rsp), %rax
    movq    %rbp, %rbx
    imulq   %rdi, %rbx
    leaq    (%rax,%rbx,8), %rax

    # PF_row = F + i * nl * 8
    movq    24(%rsp), %rbx
    movq    %r15, %rcx
    imulq   %rdi, %rcx
    leaq    (%rbx,%rcx,8), %rbx

    # PD base
    movq    40(%rsp), %rcx

    xorl    %esi, %esi
_gemm2_mid:
    cmpq    %r15, %rsi
    jge     _gemm2_next_i

    leaq    4(%rsi), %rdx
    cmpq    %r15, %rdx
    jg      _gemm2_scalar_tail

    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %edx, %edx
_gemm2_inner_vec:
    cmpq    %rbp, %rdx
    jge     _gemm2_store_vec

    movsd   (%rax,%rdx,8), %xmm1
    vmovddup %xmm1, %ymm1

    # bvec = D[k][j..j+3] = D + k*nl*8 + j*8
    movq    %r15, %r8
    imulq   %rdx, %r8
    leaq    (%rcx,%r8,8), %r8
    leaq    (%r8,%rsi,8), %r8
    vmovupd (%r8), %ymm2

    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    incq    %rdx
    jmp     _gemm2_inner_vec

_gemm2_store_vec:
    vmovupd %ymm0, (%rbx,%rsi,8)
    addq    $4, %rsi
    jmp     _gemm2_mid

_gemm2_scalar_tail:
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

_gemm2_done:
    # ========================================================================
    # GEMM 3: G = E * F
    # E: ni x nj (ptr at 0(%rsp), now contains A*B)
    # F: nj x nl (ptr at 24(%rsp), now contains C*D)
    # G: ni x nl (ptr in r10)
    # rows=ni=r12, cols=nl=r15, red=nj=r13
    # ========================================================================
    xorl    %edi, %edi
_gemm3_outer:
    cmpq    %r12, %rdi
    jge     _gemm3_done

    # PE_row = E + i * nj * 8
    movq    0(%rsp), %rax
    movq    %r13, %rbx
    imulq   %rdi, %rbx
    leaq    (%rax,%rbx,8), %rax

    # PG_row = G + i * nl * 8
    movq    %r15, %rcx
    imulq   %rdi, %rcx
    leaq    (%r10,%rcx,8), %rbx

    # PF base
    movq    24(%rsp), %rcx

    xorl    %esi, %esi
_gemm3_mid:
    cmpq    %r15, %rsi
    jge     _gemm3_next_i

    leaq    4(%rsi), %rdx
    cmpq    %r15, %rdx
    jg      _gememm3_scalar_tail

    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %edx, %edx
_gemm3_inner_vec:
    cmpq    %r13, %rdx
    jge     _gemm3_store_vec

    movsd   (%rax,%rdx,8), %xmm1
    vmovddup %xmm1, %ymm1

    # bvec = F[k][j..j+3] = F + k*nl*8 + j*8
    movq    %r15, %r8
    imulq   %rdx, %r8
    leaq    (%rcx,%r8,8), %r8
    leaq    (%r8,%rsi,8), %r8
    vmovupd (%r8), %ymm2

    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    incq    %rdx
    jmp     _gemm3_inner_vec

_gemm3_store_vec:
    vmovupd %ymm0, (%rbx,%rsi,8)
    addq    $4, %rsi
    jmp     _gemm3_mid

_gemm3_scalar_tail:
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

_gemm3_done:
    # ========================================================================
    # Epilogue
    # ========================================================================
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

    .section .note.GNU-stack,"",@progbits
