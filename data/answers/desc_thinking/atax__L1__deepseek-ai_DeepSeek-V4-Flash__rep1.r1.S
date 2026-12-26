    .text
    .globl atax
    .type atax, @function

atax:
    # Prologue
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp           # align stack

    # Save arguments
    movq    %rdi, %r12         # m
    movq    %rsi, %r13         # n
    movq    %rdx, %r14         # A
    movq    %rcx, %r15         # x
    movq    %r8, %rbx          # y
    movq    %r9, %rbp          # tmp

    # Zero out y array (n doubles)
    xorl    %eax, %eax
    movq    %r13, %rcx
    movq    %rbx, %rdi
    xorl    %eax, %eax
    pxor    %xmm0, %xmm0
1:
    testq   %rcx, %rcx
    jz      2f
    movsd   %xmm0, (%rdi)
    addq    $8, %rdi
    decq    %rcx
    jmp     1b
2:

    # Main loops
    xorq    %r9, %r9           # i = 0 (row index)
    movq    %r12, %r10         # m

.row_loop:
    # compute tmp[i] = sum_j A[i*n + j] * x[j]
    vxorpd  %ymm0, %ymm0, %ymm0   # zero accumulator for 4-wide
    vxorpd  %ymm1, %ymm1, %ymm1   # zero accumulator for remainder
    movq    %r9, %rax
    imulq   %r13, %rax             # rax = i * n
    leaq    (%r14,%rax,8), %rsi    # rsi = &A[i][0]
    movq    %r15, %rdi             # rdi = x
    xorq    %rcx, %rcx             # j = 0

    # process 4 elements at a time
    movq    %r13, %r11
    andq    $-4, %r11              # r11 = floor(n/4)*4

.loop_j_4:
    cmpq    %r11, %rcx
    jge     .loop_j_rem
    vmovupd (%rsi,%rcx,8), %ymm2
    vmovupd (%rdi,%rcx,8), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $4, %rcx
    jmp     .loop_j_4

.loop_j_rem:
    cmpq    %r13, %rcx
    jge     .done_j
    vmovsd  (%rsi,%rcx,8), %xmm2
    vmovsd  (%rdi,%rcx,8), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    incq    %rcx
    jmp     .loop_j_rem

.done_j:
    # Combine accumulators
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm0, %xmm2, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm1, %xmm0    # tmp[i] in xmm0

    # Store tmp[i]
    movq    %rbp, %rax
    movq    %r9, %rdx
    vmovsd  %xmm0, (%rax,%rdx,8)

    # Now update y[j] += A[i][j] * tmp[i]
    vbroadcastsd %xmm0, %ymm4
    movq    %r9, %rax
    imulq   %r13, %rax
    leaq    (%r14,%rax,8), %rsi    # &A[i][0]
    movq    %rbx, %rdi             # y pointer
    xorq    %rcx, %rcx             # j = 0

.loop_jy_4:
    cmpq    %r11, %rcx
    jge     .loop_jy_rem
    vmovupd (%rsi,%rcx,8), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm6
    vmovupd (%rdi,%rcx,8), %ymm7
    vaddpd  %ymm6, %ymm7, %ymm7
    vmovupd %ymm7, (%rdi,%rcx,8)
    addq    $4, %rcx
    jmp     .loop_jy_4

.loop_jy_rem:
    cmpq    %r13, %rcx
    jge     .done_jy
    vmovsd  (%rsi,%rcx,8), %xmm5
    vmulsd  %xmm0, %xmm5, %xmm5
    vaddsd  (%rdi,%rcx,8), %xmm5, %xmm5
    vmovsd  %xmm5, (%rdi,%rcx,8)
    incq    %rcx
    jmp     .loop_jy_rem

.done_jy:
    # Move to next row
    incq    %r9
    cmpq    %r9, %r10
    jne     .row_loop

    # Epilogue
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size atax, .-atax
