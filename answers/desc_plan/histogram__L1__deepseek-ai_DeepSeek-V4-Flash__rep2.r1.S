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
    vmovdqu %ymm0, (%rbx, %r8, 32)
    incq %r8
    jmp .Lzero_vec

.Lzero_tail:
    # scalar tail for remaining elements
    xorl %r10d, %r10d
.Lzero_tail_loop:
    cmpq %rdi, %r10
    jae .Lzero_done
    movq $0, (%rbx, %r10, 8)
    incq %r10
    jmp .Lzero_tail_loop

.Lzero_done:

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

    # load 4 indices (each index is 8 bytes, so offset = %r8 * 32)
    vmovdqu (%rsi, %r8, 8), %ymm1
    # but we need to multiply by 4 because each element is 8 bytes, so scale is 8
    # actually: offset = %r8 * 4 * 8 = %r8 * 32, so use scale 8 with index = %r8 * 4
    # simplest: use lea to compute offset, or use explicit scale 8 with shifted index

    # Instead, compute offset in a temporary register
    # We'll use %r9 as temporary for offset
    # But %r9 is already used; let's use %r11
    movq %r8, %r11
    shlq $2, %r11            # %r11 = %r8 * 4
    vmovdqu (%rsi, %r11, 8), %ymm1   # offset = %r11 * 8 = %r8 * 32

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
    shlq $2, %r11            # %r11 = %r14 * 4
    leaq (%rsi, %r11, 8), %rsi   # data + %r11*8 = data + %r14*32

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
