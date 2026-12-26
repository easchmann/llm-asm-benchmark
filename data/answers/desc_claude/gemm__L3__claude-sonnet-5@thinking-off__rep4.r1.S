.globl gemm
.type gemm,@function

# void gemm(long ni, long nj, long nk, double alpha, double beta,
#            double *C, const double *A, const double *B)
#
# Integer args: rdi=ni, rsi=nj, rdx=nk, rcx=C, r8=A, r9=B
# FP args: xmm0=alpha, xmm1=beta

gemm:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    testq   %rdi, %rdi
    jle     .Ldone
    testq   %rsi, %rsi
    jle     .Ldone
    testq   %rdx, %rdx
    jle     .Lscale_only_check

    # Save args into stable registers
    # We'll use:
    # r10 = ni, r11 = nj, r12 = nk
    # r13 = C, r14 = A, r15 = B
    movq    %rdi, %r10
    movq    %rsi, %r11
    movq    %rdx, %r12
    movq    %rcx, %r13
    movq    %r8,  %r14
    movq    %r9,  %r15

    # broadcast alpha and beta into ymm registers
    vmovddup %xmm0, %xmm2      # alpha dup
    vinsertf128 $1, %xmm2, %ymm2, %ymm2   # ymm2 = alpha,alpha,alpha,alpha
    vmovddup %xmm1, %xmm3      # beta dup
    vinsertf128 $1, %xmm3, %ymm3, %ymm3   # ymm3 = beta,beta,beta,beta

    xorq    %rax, %rax         # rax = i
.Lrow_loop:
    cmpq    %r10, %rax
    jge     .Ldone

    # C_row = C + i*nj
    movq    %rax, %rbx
    imulq   %r11, %rbx
    leaq    (%r13,%rbx,8), %rbp   # rbp = pointer to C row (persist across k loop)

    # Step 1: scale C row by beta: C[j] *= beta, for j in [0, nj)
    xorq    %rcx, %rcx
.Lscale_vec:
    leaq    4(%rcx), %r9
    cmpq    %r11, %r9
    jg      .Lscale_tail
    vmovupd (%rbp,%rcx,8), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rbp,%rcx,8)
    movq    %r9, %rcx
    jmp     .Lscale_vec
.Lscale_tail:
    cmpq    %r11, %rcx
    jge     .Lscale_done
    vmovsd  (%rbp,%rcx,8), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%rbp,%rcx,8)
    incq    %rcx
    jmp     .Lscale_tail
.Lscale_done:

    # A_row = A + i*nk
    movq    %rax, %rbx
    imulq   %r12, %rbx
    leaq    (%r14,%rbx,8), %r8    # r8 = pointer into A row, persists; advance per k

    xorq    %rcx, %rcx            # rcx = k counter
.Lk_loop:
    cmpq    %r12, %rcx
    jge     .Lk_done

    # load A[i][k], multiply by alpha -> scalar broadcast
    vmovsd  (%r8,%rcx,8), %xmm5
    vmulsd  %xmm0, %xmm5, %xmm5      # xmm5 = alpha * A[i][k]
    vmovddup %xmm5, %xmm5
    vinsertf128 $1, %xmm5, %ymm5, %ymm5   # ymm5 broadcast

    # B_row = B + k*nj
    movq    %rcx, %rbx
    imulq   %r11, %rbx
    leaq    (%r15,%rbx,8), %r9    # r9 = pointer to B row

    xorq    %rdx, %rdx             # rdx = j counter
.Lj_vec:
    leaq    4(%rdx), %rdi
    cmpq    %r11, %rdi
    jg      .Lj_tail
    vmovupd (%rbp,%rdx,8), %ymm6      # C row chunk
    vmovupd (%r9,%rdx,8), %ymm7       # B row chunk
    vfmadd231pd %ymm5, %ymm7, %ymm6   # ymm6 += ymm5 * ymm7  (alpha*A * B + C)
    vmovupd %ymm6, (%rbp,%rdx,8)
    movq    %rdi, %rdx
    jmp     .Lj_vec
.Lj_tail:
    cmpq    %r11, %rdx
    jge     .Lj_done
    vmovsd  (%rbp,%rdx,8), %xmm6
    vmovsd  (%r9,%rdx,8), %xmm7
    vfmadd231sd %xmm5, %xmm7, %xmm6
    vmovsd  %xmm6, (%rbp,%rdx,8)
    incq    %rdx
    jmp     .Lj_tail
.Lj_done:

    incq    %rcx
    jmp     .Lk_loop
.Lk_done:

    incq    %rax
    jmp     .Lrow_loop

.Lscale_only_check:
    # nk == 0: just scale C by beta, result is C *= beta (sum over empty k is 0)
    movq    %rdi, %r10
    movq    %rsi, %r11
    movq    %rcx, %r13

    vmovddup %xmm1, %xmm3
    vinsertf128 $1, %xmm3, %ymm3, %ymm3

    xorq    %rax, %rax
.Lrow_loop2:
    cmpq    %r10, %rax
    jge     .Ldone

    movq    %rax, %rbx
    imulq   %r11, %rbx
    leaq    (%r13,%rbx,8), %rbp

    xorq    %rcx, %rcx
.Lscale_vec2:
    leaq    4(%rcx), %r9
    cmpq    %r11, %r9
    jg      .Lscale_tail2
    vmovupd (%rbp,%rcx,8), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rbp,%rcx,8)
    movq    %r9, %rcx
    jmp     .Lscale_vec2
.Lscale_tail2:
    cmpq    %r11, %rcx
    jge     .Lscale_done2
    vmovsd  (%rbp,%rcx,8), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%rbp,%rcx,8)
    incq    %rcx
    jmp     .Lscale_tail2
.Lscale_done2:
    incq    %rax
    jmp     .Lrow_loop2

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size gemm, .-gemm
