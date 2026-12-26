    .text
    .globl sort8
    .type sort8, @function

# void sort8(long n, long *a)
# n is a multiple of 8, a points to the array.
sort8:
    # Save callee-saved registers we will use
    pushq   %rbx
    pushq   %r12
    pushq   %r13

    # %rdi = n, %rsi = a
    movq    %rdi, %r13
    shrq    $3, %r13            # r13 = number of 8-element groups

    testq   %r13, %r13
    jz      .Ldone              # if zero groups, return

    movq    %rsi, %r12          # r12 = pointer to current group
    xorl    %ebx, %ebx          # group index = 0

.Lloop:
    # Load 8 longs from [r12] into two YMM registers
    vmovdqu (%r12), %ymm0
    vmovdqu 32(%r12), %ymm1

    # Extract the 8 64-bit values into general-purpose registers
    # Note: we use r8-r15 as scratch (caller-saved)
    vmovq   %xmm0, %r8
    vpextrq $1, %xmm0, %r9
    vextracti128 $1, %ymm0, %xmm2
    vmovq   %xmm2, %r10
    vpextrq $1, %xmm2, %r11

    vmovq   %xmm1, %r14
    vpextrq $1, %xmm1, %r15
    vextracti128 $1, %ymm1, %xmm2
    vmovq   %xmm2, %rax
    vpextrq $1, %xmm2, %rcx

    # Sorting network for 8 elements in r8, r9, r10, r11, r14, r15, rax, rcx
    # Sort ascending.

    # Stage 1: compare (0,1), (2,3), (4,5), (6,7)
    movq    %r8, %rdx
    cmpq    %r9, %rdx
    jle     .Lc1
    xchgq   %r8, %r9
.Lc1:
    movq    %r10, %rdx
    cmpq    %r11, %rdx
    jle     .Lc2
    xchgq   %r10, %r11
.Lc2:
    movq    %r14, %rdx
    cmpq    %r15, %rdx
    jle     .Lc3
    xchgq   %r14, %r15
.Lc3:
    movq    %rax, %rdx
    cmpq    %rcx, %rdx
    jle     .Lc4
    xchgq   %rax, %rcx
.Lc4:

    # Stage 2: compare (0,2), (1,3), (4,6), (5,7)
    movq    %r8, %rdx
    cmpq    %r10, %rdx
    jle     .Lc5
    xchgq   %r8, %r10
.Lc5:
    movq    %r9, %rdx
    cmpq    %r11, %rdx
    jle     .Lc6
    xchgq   %r9, %r11
.Lc6:
    movq    %r14, %rdx
    cmpq    %rax, %rdx
    jle     .Lc7
    xchgq   %r14, %rax
.Lc7:
    movq    %r15, %rdx
    cmpq    %rcx, %rdx
    jle     .Lc8
    xchgq   %r15, %rcx
.Lc8:

    # Stage 3: compare (1,2), (5,6)
    movq    %r9, %rdx
    cmpq    %r10, %rdx
    jle     .Lc9
    xchgq   %r9, %r10
.Lc9:
    movq    %r15, %rdx
    cmpq    %rax, %rdx
    jle     .Lc10
    xchgq   %r15, %rax
.Lc10:

    # Stage 4: compare (0,1), (2,3), (4,5), (6,7)
    movq    %r8, %rdx
    cmpq    %r9, %rdx
    jle     .Lc11
    xchgq   %r8, %r9
.Lc11:
    movq    %r10, %rdx
    cmpq    %r11, %rdx
    jle     .Lc12
    xchgq   %r10, %r11
.Lc12:
    movq    %r14, %rdx
    cmpq    %r15, %rdx
    jle     .Lc13
    xchgq   %r14, %r15
.Lc13:
    movq    %rax, %rdx
    cmpq    %rcx, %rdx
    jle     .Lc14
    xchgq   %rax, %rcx
.Lc14:

    # Stage 5: compare (0,4), (1,5), (2,6), (3,7)
    movq    %r8, %rdx
    cmpq    %r14, %rdx
    jle     .Lc15
    xchgq   %r8, %r14
.Lc15:
    movq    %r9, %rdx
    cmpq    %r15, %rdx
    jle     .Lc16
    xchgq   %r9, %r15
.Lc16:
    movq    %r10, %rdx
    cmpq    %rax, %rdx
    jle     .Lc17
    xchgq   %r10, %rax
.Lc17:
    movq    %r11, %rdx
    cmpq    %rcx, %rdx
    jle     .Lc18
    xchgq   %r11, %rcx
.Lc18:

    # Now the 8 values are sorted in:
    #   r8 < r9 < r10 < r11 < r14 < r15 < rax < rcx

    # Pack back into YMM registers
    vmovq   %r8, %xmm0
    vpinsrq $1, %r9, %xmm0, %xmm0
    vmovq   %r10, %xmm2
    vpinsrq $1, %r11, %xmm2, %xmm2
    vinserti128 $1, %xmm2, %ymm0, %ymm0

    vmovq   %r14, %xmm1
    vpinsrq $1, %r15, %xmm1, %xmm1
    vmovq   %rax, %xmm2
    vpinsrq $1, %rcx, %xmm2, %xmm2
    vinserti128 $1, %xmm2, %ymm1, %ymm1

    # Store back
    vmovdqu %ymm0, (%r12)
    vmovdqu %ymm1, 32(%r12)

    # Advance to next group
    addq    $64, %r12
    incq    %rbx
    cmpq    %r13, %rbx
    jl      .Lloop

.Ldone:
    # Restore callee-saved registers
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size sort8, .-sort8
