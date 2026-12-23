.text
.globl trmm
.type trmm, @function

# void trmm(long m, long n, double alpha, const double *A, double *B)
# rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B

trmm:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14

    testq   %rdi, %rdi
    jle     .Ldone
    testq   %rsi, %rsi
    jle     .Ldone

    vmovsd  %xmm0, %xmm0, %xmm5   # xmm5 = scalar alpha (preserved)
    vmovddup %xmm5, %xmm0
    vinsertf128 $1, %xmm0, %ymm0, %ymm1   # ymm1 = [alpha x4]

    movq    %rdi, %r8        # r8 = m
    movq    %rsi, %r9        # r9 = n
    movq    %rdx, %r10       # r10 = A
    movq    %rcx, %r11       # r11 = B

    leaq    (,%r9,8), %r12   # r12 = n*8

    xorq    %rax, %rax       # rax = i
.Louter_i:
    cmpq    %r8, %rax
    jge     .Ldone

    movq    %rax, %r13
    imulq   %r12, %r13       # r13 = i*n*8
    addq    %r11, %r13       # r13 = &B[i*n] (bytes)

    xorq    %rbx, %rbx       # rbx = j
    movq    %r9, %r14
    andq    $-4, %r14        # r14 = n rounded down to mult of 4

.Lj_vec_loop:
    cmpq    %r14, %rbx
    jge     .Lj_vec_done

    leaq    (%r13,%rbx,8), %rbp
    vmovupd (%rbp), %ymm2

    leaq    1(%rax), %rdx
.Lk_vec_loop:
    cmpq    %r8, %rdx
    jge     .Lk_vec_done

    movq    %rdx, %rcx
    imulq   %r8, %rcx
    addq    %rax, %rcx
    leaq    (%r10,%rcx,8), %rsi
    vbroadcastsd (%rsi), %ymm3

    movq    %rdx, %rcx
    imulq   %r9, %rcx
    addq    %rbx, %rcx
    leaq    (%r11,%rcx,8), %rsi
    vmovupd (%rsi), %ymm4

    vfmadd231pd %ymm3, %ymm4, %ymm2
    incq    %rdx
    jmp     .Lk_vec_loop

.Lk_vec_done:
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rbp)

    addq    $4, %rbx
    jmp     .Lj_vec_loop

.Lj_vec_done:
.Lj_scalar_loop:
    cmpq    %r9, %rbx
    jge     .Lj_scalar_done

    leaq    (%r13,%rbx,8), %rbp
    vmovsd  (%rbp), %xmm2

    leaq    1(%rax), %rdx
.Lk_scalar_loop:
    cmpq    %r8, %rdx
    jge     .Lk_scalar_done

    movq    %rdx, %rcx
    imulq   %r8, %rcx
    addq    %rax, %rcx
    leaq    (%r10,%rcx,8), %rsi
    vmovsd  (%rsi), %xmm3

    movq    %rdx, %rcx
    imulq   %r9, %rcx
    addq    %rbx, %rcx
    leaq    (%r11,%rcx,8), %rsi
    vmovsd  (%rsi), %xmm4

    vfmadd231sd %xmm3, %xmm4, %xmm2
    incq    %rdx
    jmp     .Lk_scalar_loop

.Lk_scalar_done:
    vmulsd  %xmm5, %xmm2, %xmm2
    vmovsd  %xmm2, (%rbp)

    incq    %rbx
    jmp     .Lj_scalar_loop

.Lj_scalar_done:
    incq    %rax
    jmp     .Louter_i

.Ldone:
    vzeroupper
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size trmm, .-trmm
