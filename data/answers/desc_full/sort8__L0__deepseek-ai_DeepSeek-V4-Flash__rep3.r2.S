    .globl sort8
    .text
sort8:
    # rdi = n, rsi = a
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    xorl %eax, %eax              # g = 0

.Louter:
    cmpq %rdi, %rax
    jge .Ldone

    # rcx = a + g
    leaq (%rsi,%rax,8), %rcx

    # Load 8 longs from v into ymm0
    vmovdqu (%rcx), %ymm0

    # Process 19 comparator pairs
    leaq .LNET(%rip), %rdx
    xorl %r8d, %r8d              # c = 0

.Linner:
    # Get indices
    movslq (%rdx,%r8,4), %r9     # i0
    movslq 4(%rdx,%r8,4), %r10   # i1

    # Extract the two 64-bit values at indices r9 and r10 from ymm0
    # We'll use vpermq to move both to positions 0 and 1 of ymm1
    # Then use vmovq and vpextrq
    # Build index mask for vpermq: lane0 = r9, lane1 = r10, others ignored
    movl %r9d, %r11d
    shll $3, %r11d               # r11 = r9*8, used for vpermq lane
    movl %r10d, %r12d
    shll $3, %r12d               # r12 = r10*8

    # vpermq with immediate: we need indices in 2-bit fields.
    # We'll just use a small lookup table for lane indices (0..7)
    # but since r9/r10 are 0..7, we can compute directly.
    # vpermq lane indices: bits 2:0 for dst[127:0], bits 6:4 for dst[255:128]
    # We only need dst[0] and dst[1] (64-bit lanes)
    # Actually vpermq works on 64-bit lanes; element index = r9 mod 8
    # So we build imm8 = (r10<<2) | r9
    movl %r10d, %r13d
    shll $2, %r13d
    orl %r9d, %r13d
    vpermq $0xE4, %ymm0, %ymm1   # 0xE4 = 11 10 01 00 -> lanes from 0,1,2,3 but we'll overwrite

    # Actually simpler: use vpermq with imm to put desired lanes at positions 0 and 1
    # We'll build imm8: dst[0] = index r9, dst[1] = index r10, dst[2] = 0, dst[3] = 1 (dummy)
    movl %r9d, %r13d
    shll $3, %r13d               # r13 = r9*8, only 2 bits matter for 4 lanes? vpermq uses 2-bit fields per lane
    movl %r10d, %r14d
    shll $3, %r14d
    # Actually vpermq imm8: bits 1:0 = lane0, bits 3:2 = lane1, bits 5:4 = lane2, bits 7:6 = lane3
    # We need lane0 = r9, lane1 = r10, lane2/3 don't matter (we can set to 0,1)
    movl %r9d, %r13d
    movl %r10d, %r14d
    shll $2, %r14d
    orl %r13d, %r14d
    orl $0x10, %r14d             # lane2 = 1 (bits 5:4 = 01) -> 0x10
    orl $0x40, %r14d             # lane3 = 1 (bits 7:6 = 01) -> 0x40
    # %r14d now has imm8
    movl %r14d, %r15d
    vpermq %r15d, %ymm0, %ymm1   # vpermq with register? No, vpermq immediate is only imm8, so we need to encode it.

    # Actually vpermq immediate is a 8-bit immediate, so we must compute at assembly time.
    # Since r9/r10 are runtime, we cannot use immediate instruction with runtime values.
    # So we must use a different extraction method: store ymm0 to stack and load with normal mov.

    # Simpler: store ymm0 to memory and load with movq
    subq $32, %rsp
    vmovdqu %ymm0, (%rsp)
    movq (%rsp,%r9,8), %r11      # lo
    movq (%rsp,%r10,8), %r12     # hi
    cmpq %r12, %r11
    jle .Lno_swap

    # swap: store hi at i0, lo at i1
    movq %r12, (%rsp,%r9,8)
    movq %r11, (%rsp,%r10,8)
    vmovdqu (%rsp), %ymm0
    addq $32, %rsp
    jmp .Lswap_done

.Lno_swap:
    addq $32, %rsp

.Lswap_done:
    # next comparator
    incl %r8d
    cmpl $19, %r8d
    jl .Linner

    vmovdqu %ymm0, (%rcx)
    addq $8, %rax
    jmp .Louter

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.section .rodata
.LNET:
    .long 0,1
    .long 2,3
    .long 4,5
    .long 6,7
    .long 0,2
    .long 1,3
    .long 4,6
    .long 5,7
    .long 1,2
    .long 5,6
    .long 0,4
    .long 3,7
    .long 1,5
    .long 2,6
    .long 1,4
    .long 3,6
    .long 2,4
    .long 3,5
    .long 3,4
