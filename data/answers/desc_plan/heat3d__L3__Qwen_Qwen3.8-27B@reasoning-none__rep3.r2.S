# x86-64 Linux, AT&T syntax
# void heat3d(long tsteps, long n, double *A, double *B)

    .text
    .globl heat3d
    .type heat3d, @function
    .align 16

    .section .rodata
.align 8
.Lconst_0125:
    .quad 0x3FCA000000000000

    .section .text

heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    pushq   %r10
    pushq   %r8
    pushq   %r9
    pushq   %rcx
    pushq   %rdx
    pushq   %rdi
    pushq   %rsi

    movq    %rdi, %r11          # tsteps
    movq    %rsi, %r10          # n
    movq    %rdx, %r12          # A
    movq    %rcx, %r13          # B

    # Strides
    movq    %r10, %r8
    leaq    (, %r8, 8), %r9     # stride_j = n*8
    movq    %r10, %rax
    mulq    %r10, %rax
    leaq    (, %rax, 8), %r15   # stride_i = n*n*8
    leaq    -1(%r10), %r14      # n-1

    movsd   .Lconst_0125(%rip), %xmm15

    testq   %r11, %r11
    jle     heat3d_done

time_loop:
    # Sweep A -> B
    movq    %r12, %rbx          # src = A
    movq    %r13, %rdx          # dst = B
    call    do_sweep

    # Sweep B -> A
    movq    %r13, %rbx          # src = B
    movq    %r12, %rdx          # dst = A
    call    do_sweep

    decq    %r11
    jg      time_loop

heat3d_done:
    popq    %rsi
    popq    %rdi
    popq    %rdx
    popq    %rcx
    popq    %r9
    popq    %r8
    popq    %r10
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

# do_sweep:
#   %rbx = src
#   %rdx = dst
#   %r10 = n
#   %r15 = stride_i
#   %r9 = stride_j
#   %r14 = n-1
#   %xmm15 = 0.125

do_sweep:
    pushq   %r8
    pushq   %r9
    pushq   %r10
    pushq   %r11
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %r14, %r11          # n-1
    movq    %r10, %r10
    movq    %r15, %r15          # stride_i
    movq    %r9, %r8            # stride_j (r8)
    movq    %r14, %r14          # n-1 (keep in r14)

    # i loop
    movq    $1, %r12

i_loop:
    cmpq    %r12, %r14
    jge     i_loop_end

    # j loop
    movq    $1, %r13

j_loop:
    cmpq    %r13, %r14
    jge     j_loop_end

    # k loop
    movq    $1, %r11

k_loop:
    cmpq    %r11, %r14
    jge     k_loop_end

    # index = (i*n + j)*n + k
    movq    %r12, %rax
    imulq   %r10, %rax
    addq    %r13, %rax
    imulq   %r10, %rax
    addq    %r11, %rax
    leaq    (, %rax, 8), %rax

    leaq    (%rbx, %rax, 1), %rdi

    movsd   (%rdi), %xmm0

    movq    %rdi, %rsi
    subq    %r15, %rsi
    movsd   (%rsi), %xmm1

    movq    %rdi, %rsi
    addq    %r15, %rsi
    movsd   (%rsi), %xmm2

    movq    %rdi, %rsi
    subq    %r8, %rsi
    movsd   (%rsi), %xmm3

    movq    %rdi, %rsi
    addq    %r8, %rsi
    movsd   (%rsi), %xmm4

    leaq    -8(%rdi), %rsi
    movsd   (%rsi), %xmm5

    leaq    8(%rdi), %rsi
    movsd   (%rsi), %xmm6

    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    addsd   %xmm4, %xmm1
    addsd   %xmm5, %xmm1
    addsd   %xmm6, %xmm1

    movsd   %xmm0, %xmm7
    addsd   %xmm0, %xmm7
    addsd   %xmm7, %xmm1

    mulsd   %xmm15, %xmm1

    leaq    (%rdx, %rax, 1), %rsi
    movsd   %xmm1, (%rsi)

    incq    %r11
    jmp     k_loop

k_loop_end:
    incq    %r13
    jmp     j_loop

j_loop_end:
    incq    %r12
    jmp     i_loop

i_loop_end:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %r11
    popq    %r10
    popq    %r9
    popq    %r8
    ret

.size heat3d, .-heat3d
