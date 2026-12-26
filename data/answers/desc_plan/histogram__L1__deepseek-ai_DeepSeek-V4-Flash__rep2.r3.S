.globl histogram
histogram:
    # Save callee-saved registers we will use
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14

    # Save arguments
    movq %rdi, %r13          # n
    movq %rsi, %rsi          # data (kept in %rsi)
    movq %rdx, %r12          # nbins
    movq %rcx, %rbx          # hist base

    # ---- Zero hist array ----
    vxorps %ymm0, %ymm0, %ymm0   # zero vector

    # nbins / 4 => %r9, nbins % 4 => %rdi
    movq %r12, %rdi
    movq %rdi, %rax
    shrq $2, %rax            # quotient = nbins / 4
    movq %rax, %r9
    andq $3, %rdi            # remainder = nbins % 4

    # vector loop for full 4-element groups
    xorl %r8d, %r8d          # group index
.Lzero_vec:
    cmpq %r9, %r8
    jae .Lzero_tail
    # each group is 4 longs = 32 bytes, so offset = %r8 * 32
    movq %r8, %r11
    shlq $5, %r11
    vmovdqu %ymm0, (%rbx, %r11)
    incq %r8
    jmp .Lzero_vec

.Lzero_tail:
    # scalar tail for remaining elements
    # tail starts at index = %r9 * 4, offset = %r9 * 32
    movq %r9, %r11
    shlq $5, %r11
    addq %r11, %rbx
    xorl %r10d, %r10d
.Lzero_tail_loop:
    cmpq %rdi, %r10
    jae .Lzero_done
    movq $0, (%rbx, %r10, 8)
    incq %r10
    jmp .Lzero_tail_loop

.Lzero_done:
    # restore hist base (in case we modified %rbx)
    movq %rcx, %rbx

    # ---- Main counting loop ----
    # n / 4 => %r14, n % 4 => %r13
    movq %r13, %rax
    shrq $2, %rax
    movq %rax, %r14          # number of 4-element groups
    andq $3, %r13            # remainder

    xorl %r8d, %r8d          # group index
.Lmain_loop:
    cmpq %r14, %r8
    jae .Ltail_start

    # compute offset in %r11 = %r8 * 32
    movq %r8, %r11
    shlq $5, %r11            # %r11 = %r8 * 32
    vmovdqu (%rsi, %r11), %ymm1   # load 4 indices

    # extract and increment each
    vmovq %xmm1, %rax
    incq (%rbx, %rax, 8)

    vpextrq $1, %xmm1, %rax
    incq (%rbx, %rax, 8)

    vpextrq $2, %xmm1, %rax
    incq (%rbx, %rax, 8)

    vpextrq $3, %xmm1, %rax
    incq (%rbx, %rax, 8)

    incq %r8
    jmp .Lmain_loop

.Ltail_start:
    # advance data pointer to first tail element
    # tail starts at index = %r14 * 4, so offset = %r14 * 32
    movq %r14, %r11
    shlq $5, %r11            # %r11 = %r14 * 32
    addq %r11, %rsi

    xorl %r10d, %r10d        # tail index
.Ltail_loop:
    cmpq %r13, %r10
    jae .Ldone
    movq (%rsi, %r10, 8), %rax
    incq (%rbx, %rax, 8)
    incq %r10
    jmp .Ltail_loop

.Ldone:
    # restore callee-saved registers
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
