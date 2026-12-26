.text
.globl trmm
.type trmm, @function

trmm:
    # System V calling convention:
    # rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
    # Save callee-saved registers we'll use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11

    # Save arguments
    movq    %rdi, %r12      # r12 = m
    movq    %rsi, %r13      # r13 = n
    movq    %rdx, %r14      # r14 = A
    movq    %rcx, %r15      # r15 = B
    movsd   %xmm0, %xmm1    # xmm1 = alpha

    # If m <= 0, just return (though m >= 1 per spec)
    cmpq    $1, %r12
    jl      .Lret

    # i = 0
    xorq    %r11, %r11

.Li_loop:
    cmpq    %r12, %r11
    jge     .Ldone

    # For row i, compute:
    # B[i][j] = alpha * (B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j])
    # Process j from 0 to n-1
    xorq    %rax, %rax      # rax = j

.Lj_loop:
    cmpq    %r13, %rax
    jge     .Lnext_i

    # Load B[i][j]
    movq    %r11, %rcx
    imulq   %r13, %rcx
    addq    %rax, %rcx
    movsd   (%r15,%rcx,8), %xmm2

    # sum = 0
    xorpd   %xmm3, %xmm3

    # k = i+1
    movq    %r11, %rbx
    incq    %rbx

.Lk_loop:
    cmpq    %r12, %rbx
    jge     .Lk_done

    # A[k][i] at A + (k*m + i)*8
    movq    %rbx, %rcx
    imulq   %r12, %rcx
    addq    %r11, %rcx
    movsd   (%r14,%rcx,8), %xmm4

    # B[k][j] at B + (k*n + j)*8
    movq    %rbx, %rcx
    imulq   %r13, %rcx
    addq    %rax, %rcx
    movsd   (%r15,%rcx,8), %xmm5

    # sum += A[k][i] * B[k][j]
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm3

    incq    %rbx
    jmp     .Lk_loop

.Lk_done:
    # B[i][j] = alpha * (B[i][j] + sum)
    addsd   %xmm3, %xmm2
    mulsd   %xmm1, %xmm2

    # Write back to B[i][j]
    movq    %r11, %rcx
    imulq   %r13, %rcx
    addq    %rax, %rcx
    movsd   %xmm2, (%r15,%rcx,8)

    incq    %rax
    jmp     .Lj_loop

.Lnext_i:
    incq    %r11
    jmp     .Li_loop

.Ldone:
    # Nothing to do, B has been modified in place

.Lret:
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size trmm, .-trmm
