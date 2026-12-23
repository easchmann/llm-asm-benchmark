# long cholesky(long n, double *A)
# rdi = n, rsi = A
# Returns 0 on success, j+1 on failure.

.globl cholesky
.type cholesky, @function

cholesky:
    pushq   %rbx
    pushq   %r12

    movq    %rdi, %r8
    movq    %rsi, %r9
    xorq    %r10, %r10

.Lj_loop:
    cmpq    %r8, %r10
    jge     .Ldone

    movq    %r10, %rax
    imulq   %r8, %rax
    addq    %r10, %rax
    movsd   (%r9,%rax,8), %xmm0

    movq    %r10, %rax
    imulq   %r8, %rax
    xorq    %rcx, %rcx

.Lk_loop:
    cmpq    %r10, %rcx
    jge     .Lk_done
    leaq    (%rax,%rcx), %rdx
    movsd   (%r9,%rdx,8), %xmm1
    mulsd   %xmm1, %xmm1
    subsd   %xmm1, %xmm0
    incq    %rcx
    jmp     .Lk_loop

.Lk_done:
    xorpd   %xmm2, %xmm2
    comisd  %xmm2, %xmm0
    jbe     .Lfail

    sqrtsd  %xmm0, %xmm0

    movq    %r10, %rdx
    imulq   %r8, %rdx
    addq    %r10, %rdx
    movsd   %xmm0, (%r9,%rdx,8)

    movq    %r10, %r11
    incq    %r11

.Li_loop:
    cmpq    %r8, %r11
    jge     .Li_done

    movq    %r11, %rax
    imulq   %r8, %rax
    movq    %rax, %r12
    addq    %r10, %rax
    movsd   (%r9,%rax,8), %xmm3

    movq    %r10, %rbx
    imulq   %r8, %rbx
    xorq    %rcx, %rcx

.Lk2_loop:
    cmpq    %r10, %rcx
    jge     .Lk2_done
    leaq    (%r12,%rcx), %rdx
    movsd   (%r9,%rdx,8), %xmm1
    leaq    (%rbx,%rcx), %rdx
    movsd   (%r9,%rdx,8), %xmm4
    mulsd   %xmm4, %xmm1
    subsd   %xmm1, %xmm3
    incq    %rcx
    jmp     .Lk2_loop

.Lk2_done:
    divsd   %xmm0, %xmm3
    movq    %r12, %rdx
    addq    %r10, %rdx
    movsd   %xmm3, (%r9,%rdx,8)

    incq    %r11
    jmp     .Li_loop

.Li_done:
    incq    %r10
    jmp     .Lj_loop

.Lfail:
    leaq    1(%r10), %rax
    popq    %r12
    popq    %rbx
    ret

.Ldone:
    xorq    %rax, %rax
    popq    %r12
    popq    %rbx
    ret

.size cholesky, .-cholesky
