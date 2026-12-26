    .text
    .globl mvt
    .type mvt, @function

// void mvt(long n, double *x1, double *x2,
//         const double *y_1, const double *y_2, const double *A)
mvt:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r10          // n
    movq    %rsi, %r11          // x1
    movq    %rdx, %r12          // x2
    movq    %rcx, %r13          // y_1
    movq    %r8,  %r14          // y_2
    movq    %r9,  %r15          // A

    xorq    %rbx, %rbx          // i = 0
.Lrow:
    cmpq    %r10, %rbx
    jge     .Lfin

    // compute x1[i]
    movsd   (%r11,%rbx,8), %xmm0
    xorq    %rcx, %rcx          // j = 0
    movq    %rbx, %r8
    imulq   %r10, %r8           // r8 = i*n
.Lx1:
    cmpq    %r10, %rcx
    jge     .x1done

    movq    %r8, %rax
    addq    %rcx, %rax
    leaq    (%r15,%rax,8), %r9
    movsd   (%r9), %xmm1
    movsd   (%r13,%rcx,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rcx
    jmp     .Lx1
.x1done:
    movsd   %xmm0, (%r11,%rbx,8)

    // compute x2[i] = sum_j A[j*n + i] * y_2[j]
    movsd   (%r12,%rbx,8), %xmm0
    xorq    %rcx, %rcx
.Lx2:
    cmpq    %r10, %rcx
    jge     .x2done

    movq    %rcx, %rax
    imulq   %r10, %rax
    addq    %rbx, %rax
    leaq    (%r15,%rax,8), %r9
    movsd   (%r9), %xmm1
    movsd   (%r14,%rcx,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rcx
    jmp     .Lx2
.x2done:
    movsd   %xmm0, (%r12,%rbx,8)

    incq    %rbx
    jmp     .Lrow

.Lfin:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
.size mvt, .-mvt
