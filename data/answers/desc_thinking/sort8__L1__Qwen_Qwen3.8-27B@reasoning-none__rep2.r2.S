	.text
	.globl sort8
	.type sort8, @function

# System V x86-64 calling convention:
#   rdi = n (number of elements, multiple of 8)
#   rsi = a (pointer to array of long)

# Register mapping for the 8 elements in a group:
#   [0] = rax
#   [1] = rcx
#   [2] = rdx
#   [3] = rbx
#   [4] = r12
#   [5] = r13
#   [6] = r14
#   [7] = r15

sort8:
    # rdi = n, rsi = a
    # Number of groups = n / 8
    movq    rdi, r11
    shrq    $3, r11          # r11 = n/8 = number of groups
    testq   r11, r11
    jz      .sort8_done

.sort8_loop:
    # Load 8 qwords from [rsi], [rsi+8], ..., [rsi+56]
    movq    (%rsi),   %rax
    movq    8(%rsi),  %rcx
    movq    16(%rsi), %rdx
    movq    24(%rsi), %rbx
    movq    32(%rsi), %r12
    movq    40(%rsi), %r13
    movq    48(%rsi), %r14
    movq    56(%rsi), %r15

    # Sorting network for 8 elements
    # Mapping: 0=rax, 1=rcx, 2=rdx, 3=rbx, 4=r12, 5=r13, 6=r14, 7=r15

    # CS(0,1): rax, rcx
    cmpq    %rcx, %rax
    jbe     .cs01_skip
    xchgq   %rax, %rcx
.cs01_skip:
    # CS(2,3): rdx, rbx
    cmpq    %rbx, %rdx
    jbe     .cs23_skip
    xchgq   %rdx, %rbx
.cs23_skip:
    # CS(4,5): r12, r13
    cmpq    %r13, %r12
    jbe     .cs45_skip
    xchgq   %r12, %r13
.cs45_skip:
    # CS(6,7): r14, r15
    cmpq    %r15, %r14
    jbe     .cs67_skip
    xchgq   %r14, %r15
.cs67_skip:

    # CS(0,2): rax, rdx
    cmpq    %rdx, %rax
    jbe     .cs02_skip
    xchgq   %rax, %rdx
.cs02_skip:
    # CS(1,3): rcx, rbx
    cmpq    %rbx, %rcx
    jbe     .cs13_skip
    xchgq   %rcx, %rbx
.cs13_skip:
    # CS(4,6): r12, r14
    cmpq    %r14, %r12
    jbe     .cs46_skip
    xchgq   %r12, %r14
.cs46_skip:
    # CS(5,7): r13, r15
    cmpq    %r15, %r13
    jbe     .cs57_skip
    xchgq   %r13, %r15
.cs57_skip:

    # CS(0,4): rax, r12
    cmpq    %r12, %rax
    jbe     .cs04_skip
    xchgq   %rax, %r12
.cs04_skip:
    # CS(1,5): rcx, r13
    cmpq    %r13, %rcx
    jbe     .cs15_skip
    xchgq   %rcx, %r13
.cs15_skip:
    # CS(2,6): rdx, r14
    cmpq    %r14, %rdx
    jbe     .cs26_skip
    xchgq   %rdx, %r14
.cs26_skip:
    # CS(3,7): rbx, r15
    cmpq    %r15, %rbx
    jbe     .cs37_skip
    xchgq   %rbx, %r15
.cs37_skip:

    # CS(1,2): rcx, rdx
    cmpq    %rdx, %rcx
    jbe     .cs12_skip
    xchgq   %rcx, %rdx
.cs12_skip:
    # CS(3,4): rbx, r12
    cmpq    %r12, %rbx
    jbe     .cs34_skip
    xchgq   %rbx, %r12
.cs34_skip:
    # CS(5,6): r13, r14
    cmpq    %r14, %r13
    jbe     .cs56_skip
    xchgq   %r13, %r14
.cs56_skip:

    # CS(2,3): rdx, rbx
    cmpq    %rbx, %rdx
    jbe     .cs23b_skip
    xchgq   %rdx, %rbx
.cs23b_skip:
    # CS(4,5): r12, r13
    cmpq    %r13, %r12
    jbe     .cs45b_skip
    xchgq   %r12, %r13
.cs45b_skip:

    # CS(3,4): rbx, r12
    cmpq    %r12, %rbx
    jbe     .cs34b_skip
    xchgq   %rbx, %r12
.cs34b_skip:

    # Store back
    movq    %rax,   (%rsi)
    movq    %rcx,   8(%rsi)
    movq    %rdx,   16(%rsi)
    movq    %rbx,   24(%rsi)
    movq    %r12,   32(%rsi)
    movq    %r13,   40(%rsi)
    movq    %r14,   48(%rsi)
    movq    %r15,   56(%rsi)

    addq    $64, %rsi
    decq    %r11
    jnz     .sort8_loop

.sort8_done:
    ret

    .size sort8, .-sort8
