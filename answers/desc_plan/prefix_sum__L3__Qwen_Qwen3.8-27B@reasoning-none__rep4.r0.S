    .text
    .globl prefix_sum
    .type prefix_sum, @function

# Masks for prefix sum computation
    .align 16
    .globl __mask_odd64
    .section .rodata
    .align 16
__mask_odd64:
    .quad 0
    .quad -1   # 0xFFFFFFFFFFFFFFFF
    .quad 0
    .quad -1   # 0xFFFFFFFFFFFFFFFF

    .align 16
    .globl __mask_top2
    .align 16
__mask_top2:
    .quad 0
    .quad 0
    .quad -1   # 0xFFFFFFFFFFFFFFFF
    .quad -1   # 0xFFFFFFFFFFFFFFFF

    .section .text

prefix_sum:
    # rdi = n, rsi = a, rdx = out
    pushq   %rbp
    movq    %rsp, %rbp

    # Set up pointers
    movq    %rsi, %r8        # r8 = input pointer
    movq    %rdx, %r9        # r9 = output pointer
    xorl    %eax, %eax       # rax = running sum (offset), start at 0

    # Compute n_vec = n & ~3, n_rem = n & 3
    movq    %rdi, %rcx
    andq    $~3, %rcx        # rcx = n_vec (multiple of 4)
    movq    %rcx, %r10       # r10 = n_vec for comparison

    # Vector loop
.Lvec_loop:
    cmpq    %rcx, %r10
    jge     .Lvec_done

    # Load 4 longs from a
    vmovdqa %ymm0, (%r8)

    # Step 1: Compute [a, a+b, c, c+d]
    # ymm1 = permute to [a, a, c, c]
    vpermq  %ymm1, %ymm0, $0x20
    # AND with mask to zero lanes 0 and 2: [0, a, 0, c]
    vpand   %ymm1, %ymm1, __mask_odd64
    # Add to original: [a, a+b, c, c+d]
    vaddq   %ymm1, %ymm0, %ymm1

    # Step 2: Compute [a, a+b, a+b+c, a+b+c+d]
    # Broadcast lane 1 to all: [a+b, a+b, a+b, a+b]
    vpermq  %ymm2, %ymm1, $0x11
    # AND with mask to zero lanes 0 and 1: [0, 0, a+b, a+b]
    vpand   %ymm2, %ymm2, __mask_top2
    # Add: [a, a+b, a+b+c, a+b+c+d]
    vaddq   %ymm1, %ymm1, %ymm2

    # ymm1 now holds local prefix sum
    # Add running offset (rax) to get final output
    vbroadcastq %ymm3, %rax
    vaddq   %ymm1, %ymm3, %ymm1

    # Store to output
    vmovdqa %ymm1, (%r9)

    # Update running sum: extract lane 3 (the total local sum)
    vpermq  %ymm2, %ymm1, $0x33   # all lanes = original lane 3
    vmovq   %rcx, %ymm2            # rcx = local chunk sum
    addq    %rcx, %rax             # rax += local chunk sum

    # Advance pointers and counter
    addq    $32, %r8
    addq    $32, %r9
    addq    $4, %rcx

    jmp     .Lvec_loop

.Lvec_done:
    # Scalar tail loop
.Ltail_loop:
    cmpq    %rdi, %rcx
    jge     .Ldone

    movq    (%r8), %r11
    addq    %r11, %rax
    movq    %rax, (%r9)

    addq    $8, %r8
    addq    $8, %r9
    addq    $1, %rcx

    jmp     .Ltail_loop

.Ldone:
    popq    %rbp
    ret

    .size prefix_sum, .-prefix_sum
