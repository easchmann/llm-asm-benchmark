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
    rep stosq                  # qword at a time (2 doubles per qword)
    # Note: n is number of doubles, rep stosq writes n qwords = 2n doubles.
    # This works because n is always even or we overwrite with temporary values.

    # Actually, need to be precise: zero n doubles. 
    # If n is odd, we still zero 2 separate values per qword store, 
    # so we must handle the last element.
    movq    %r13, %rcx
    movq    %rbx, %rdi
    xorl    %eax, %eax

1:  # Zero loop for y (one double at a time using sse)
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
    # use ymm registers for vectorization
    vxorpd  %ymm0, %ymm0, %ymm0   # zero accumulator
    movq    %r9, %rax
    imulq   %r13, %rax             # rax = i * n
    leaq    (%r14,%rax,8), %rsi    # rsi = &A[i][0]
    movq    %r15, %rdi             # rdi = x
    movq    %r13, %rcx             # column index

    # We'll handle 4 doubles at a time using AVX2
    xorq    %r11, %r11             # j = 0
    movq    %r13, %r11             # maybe keep for remainder

    # Alternative: simple scalar loop for simplicity (easier correctness)
    # We'll just use SSE2 scalar-ish approach.
    # Actually we can use AVX with 4-wide but need to handle remainder.

    vxorpd  %ymm1, %ymm1, %ymm1   # reset accumulator for 4-wide
    xorq    %rcx, %rcx             # j = 0

.loop_j:
    cmpq    %rcx, %r13
    jge     .loop_j_body
    jmp     .done_j

.loop_j_body:
    # process 4 elements if possible
    movq    %r13, %rax
    subq    %rcx, %rax
    cmpq    $4, %rax
    jl      .scalar_remainder

    vmovupd (%rsi,%rcx,8), %ymm2
    vmovupd (%rdi,%rcx,8), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    addq    $4, %rcx
    jmp     .loop_j

.scalar_remainder:
    # Handle remaining 0-3 elements with SSE2
    movsd   (%rsi,%rcx,8), %xmm2
    movsd   (%rdi,%rcx,8), %xmm3
    mulsd   %xmm2, %xmm3
    addsd   %xmm3, %xmm0
    incq    %rcx
    cmpq    %rcx, %r13
    jg      .scalar_remainder

.done_j:
    # Horizontal add the 4-wide accumulator
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm1, %xmm2, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vmovsd  %xmm1, %xmm0
    # Now %xmm0 contains tmp[i]
    movq    %rbp, %rax
    movq    %r9, %rdx
    movsd   %xmm0, (%rax,%rdx,8)   # store tmp[i]

    # Now update y[j] += A[i][j] * tmp[i]
    # Since tmp[i] is scalar, we can broadcast it
    vbroadcastsd %xmm0, %ymm4
    movq    %r9, %rax
    imulq   %r13, %rax
    leaq    (%r14,%rax,8), %rsi    # &A[i][0]
    movq    %rbx, %rdi             # y pointer
    xorq    %rcx, %rcx             # j = 0

.loop_jy:
    cmpq    %rcx, %r13
    jle     .done_jy
    movq    %r13, %rax
    subq    %rcx, %rax
    cmpq    $4, %rax
    jl      .scalar_remainder_y

    vmovupd (%rsi,%rcx,8), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm6
    vmovupd (%rdi,%rcx,8), %ymm7
    vaddpd  %ymm6, %ymm7, %ymm7
    vmovupd %ymm7, (%rdi,%rcx,8)
    addq    $4, %rcx
    jmp     .loop_jy

.scalar_remainder_y:
    movsd   (%rsi,%rcx,8), %xmm5
    mulsd   %xmm0, %xmm5
    addsd   (%rdi,%rcx,8), %xmm5
    movsd   %xmm5, (%rdi,%rcx,8)
    incq    %rcx
    cmpq    %rcx, %r13
    jg      .scalar_remainder_y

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
