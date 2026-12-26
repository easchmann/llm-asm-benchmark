/* mm3: Compute E = A*B, F = C*D, G = E*F.
   All matrices row-major.
   This implementation uses AVX2 (YMM) vectorization for performance.
   No external calls.
*/

.globl mm3
.type mm3, @function

/* Internal matrix multiply:
   rdi = M, rsi = N, rdx = K,
   rcx = C, r8 = A, r9 = B
   Computes C = A * B (M x N = M x K * K x N)
*/
.Lmm_mul:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12       # M
    movq %rsi, %r13       # N
    movq %rdx, %r14       # K
    movq %rcx, %r15       # C
    movq %r8, %rbx        # A
    # r9 = B, still in r9

    xorl %edi, %edi       # i = 0
.Lm_i_loop:
    cmpq %r12, %rdi
    jge .Lm_done

    # C_i = C + i * N
    movq %r15, %r8
    movq %rdi, %rax
    imulq %r13, %rax
    shlq $3, %rax
    addq %rax, %r8        # r8 = &C[i][0]

    # Zero the row C_i[0..N-1]
    vxorpd %ymm0, %ymm0, %ymm0
    xorl %ecx, %ecx       # j = 0
.Lm_zero_loop:
    cmpq %r13, %rcx
    jge .Lm_zero_done
    # vector if remaining >= 4
    leaq -4(%r13), %rax
    cmpq %rax, %rcx
    jg .Lm_zero_scalar
    vmovupd %ymm0, (%r8,%rcx,8)
    addq $4, %rcx
    jmp .Lm_zero_loop
.Lm_zero_scalar:
    # scalar remainder
    vmovsd %xmm0, (%r8,%rcx,8)
    incq %rcx
    cmpq %r13, %rcx
    jl .Lm_zero_scalar
.Lm_zero_done:

    xorl %edx, %edx       # k = 0
.Lm_k_loop:
    cmpq %r14, %rdx
    jge .Lm_k_done

    # a = A[i*K + k]
    movq %rdi, %rax
    imulq %r14, %rax
    addq %rdx, %rax
    shlq $3, %rax
    vbroadcastsd (%rbx,%rax), %ymm1   # ymm1 = {a,a,a,a}

    # pB_k = B + k * N
    movq %r9, %rsi
    movq %rdx, %rax
    imulq %r13, %rax
    shlq $3, %rax
    addq %rax, %rsi       # rsi = &B[k][0]

    xorl %r11d, %r11d     # j = 0
.Lm_j_loop:
    cmpq %r13, %r11
    jge .Lm_j_done
    leaq -4(%r13), %rax
    cmpq %rax, %r11
    jg .Lm_j_scalar
    # Vector: C_i[j..j+3] += a * B_k[j..j+3]
    vmovupd (%r8,%r11,8), %ymm2
    vmovupd (%rsi,%r11,8), %ymm3
    vmulpd %ymm1, %ymm3, %ymm4
    vaddpd %ymm2, %ymm4, %ymm2
    vmovupd %ymm2, (%r8,%r11,8)
    addq $4, %r11
    jmp .Lm_j_loop
.Lm_j_scalar:
    # scalar remainder
    vmovsd (%r8,%r11,8), %xmm2
    vmovsd (%rsi,%r11,8), %xmm3
    vmulsd %xmm1, %xmm3, %xmm4
    vaddsd %xmm2, %xmm4, %xmm2
    vmovsd %xmm2, (%r8,%r11,8)
    incq %r11
    cmpq %r13, %r11
    jl .Lm_j_scalar
.Lm_j_done:

    incq %rdx
    jmp .Lm_k_loop
.Lm_k_done:

    incq %rdi
    jmp .Lm_i_loop
.Lm_done:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

/* Main function */
mm3:
    pushq %rbp
    movq %rsp, %rbp
    subq $128, %rsp

    # Store register arguments
    movq %rdi, -8(%rbp)   # ni
    movq %rsi, -16(%rbp)  # nj
    movq %rdx, -24(%rbp)  # nk
    movq %rcx, -32(%rbp)  # nl
    movq %r8, -40(%rbp)   # nm
    movq %r9, -48(%rbp)   # E

    # Store stack arguments
    movq 16(%rbp), %rax
    movq %rax, -56(%rbp)  # A
    movq 24(%rbp), %rax
    movq %rax, -64(%rbp)  # B
    movq 32(%rbp), %rax
    movq %rax, -72(%rbp)  # F
    movq 40(%rbp), %rax
    movq %rax, -80(%rbp)  # C
    movq 48(%rbp), %rax
    movq %rax, -88(%rbp)  # D
    movq 56(%rbp), %rax
    movq %rax, -96(%rbp)  # G

    # Compute E = A * B  (ni x nk) * (nk x nj)
    movq -8(%rbp), %rdi   # ni
    movq -16(%rbp), %rsi  # nj
    movq -24(%rbp), %rdx  # nk
    movq -48(%rbp), %rcx  # E
    movq -56(%rbp), %r8   # A
    movq -64(%rbp), %r9   # B
    call .Lmm_mul

    # Compute F = C * D  (nj x nm) * (nm x nl)
    movq -16(%rbp), %rdi  # nj
    movq -32(%rbp), %rsi  # nl
    movq -40(%rbp), %rdx  # nm
    movq -72(%rbp), %rcx  # F
    movq -80(%rbp), %r8   # C
    movq -88(%rbp), %r9   # D
    call .Lmm_mul

    # Compute G = E * F  (ni x nj) * (nj x nl)
    movq -8(%rbp), %rdi   # ni
    movq -32(%rbp), %rsi  # nl
    movq -16(%rbp), %rdx  # nj
    movq -96(%rbp), %rcx  # G
    movq -48(%rbp), %r8   # E
    movq -72(%rbp), %r9   # F
    call .Lmm_mul

    movq %rbp, %rsp
    popq %rbp
    ret

.section .note.GNU-stack,"",@progbits
