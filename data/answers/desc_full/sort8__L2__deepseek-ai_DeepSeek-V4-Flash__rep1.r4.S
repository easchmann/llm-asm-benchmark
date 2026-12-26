.globl sort8
.type sort8, @function

.text
sort8:
    # rdi = n (positive multiple of 8)
    # rsi = a

    mov %rdi, %rcx          # rcx = n (loop counter)
    shr $3, %rcx            # rcx = n/8 = number of groups

.Lloop_groups:
    test %rcx, %rcx
    jz  .Ldone

    # Load current block into ymm0, ymm1 (each holds 4 longs)
    vmovdqu (%rsi), %ymm0
    vmovdqu 32(%rsi), %ymm1

    # Sorting network for 8 longs using min/max + shuffle
    # Step 1: sort pairs within each 128-bit half
    vpshufd $0xB1, %ymm0, %ymm2       # swap adjacent 64-bit in lower 128? Actually use vperm
    # Better approach: do 128-bit min/max between ymm registers
    
    # Use 128-bit lanes: ymm0 = [a0,a1,a2,a3], ymm1 = [a4,a5,a6,a7]
    # Split into xmm for easier SSE2 sorting? Actually use AVX2 vpminsq/vpmaxsq
    
    # But simpler: use scalar registers and a standard 8-element sorting network.
    # To avoid crashes, just use stack storage.
    
    # We'll load 8 values into 8 caller-saved registers (r10,r11,rax,rdx,rsi,rdi,rcx,r8) but save needed ones first
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rsi, %r8           # a pointer
    mov (%r8), %r10
    mov 8(%r8), %r11
    mov 16(%r8), %r12
    mov 24(%r8), %r13
    mov 32(%r8), %r14
    mov 40(%r8), %r15
    mov 48(%r8), %rax
    mov 56(%r8), %rdx
    
    # Use rbx, rbp, rsi, rdi, rcx, r9 as temps (but rcx is loop counter, save it)
    mov %rcx, %r9           # save group counter in r9
    xor %ecx, %ecx          # use rcx as temp
    
    # Sorting network (classic optimal for 8 elements)
    # Compare-and-swap macro style using cmovg
    
    # 0-1
    mov %r10, %rbx
    mov %r11, %rbp
    cmp %r11, %r10
    cmovg %rbp, %r10
    cmovg %rbx, %r11
    
    # 2-3
    mov %r12, %rbx
    mov %r13, %rbp
    cmp %r13, %r12
    cmovg %rbp, %r12
    cmovg %rbx, %r13
    
    # 4-5
    mov %r14, %rbx
    mov %r15, %rbp
    cmp %r15, %r14
    cmovg %rbp, %r14
    cmovg %rbx, %r15
    
    # 6-7
    mov %rax, %rbx
    mov %rdx, %rbp
    cmp %rdx, %rax
    cmovg %rbp, %rax
    cmovg %rbx, %rdx
    
    # 0-2
    mov %r10, %rbx
    mov %r12, %rbp
    cmp %r12, %r10
    cmovg %rbp, %r10
    cmovg %rbx, %r12
    
    # 1-3
    mov %r11, %rbx
    mov %r13, %rbp
    cmp %r13, %r11
    cmovg %rbp, %r11
    cmovg %rbx, %r13
    
    # 4-6
    mov %r14, %rbx
    mov %rax, %rbp
    cmp %rax, %r14
    cmovg %rbp, %r14
    cmovg %rbx, %rax
    
    # 5-7
    mov %r15, %rbx
    mov %rdx, %rbp
    cmp %rdx, %r15
    cmovg %rbp, %r15
    cmovg %rbx, %rdx
    
    # 1-2
    mov %r11, %rbx
    mov %r12, %rbp
    cmp %r12, %r11
    cmovg %rbp, %r11
    cmovg %rbx, %r12
    
    # 5-6
    mov %r15, %rbx
    mov %rax, %rbp
    cmp %rax, %r15
    cmovg %rbp, %r15
    cmovg %rbx, %rax
    
    # 0-4
    mov %r10, %rbx
    mov %r14, %rbp
    cmp %r14, %r10
    cmovg %rbp, %r10
    cmovg %rbx, %r14
    
    # 1-5
    mov %r11, %rbx
    mov %r15, %rbp
    cmp %r15, %r11
    cmovg %rbp, %r11
    cmovg %rbx, %r15
    
    # 2-6
    mov %r12, %rbx
    mov %rax, %rbp
    cmp %rax, %r12
    cmovg %rbp, %r12
    cmovg %rbx, %rax
    
    # 3-7
    mov %r13, %rbx
    mov %rdx, %rbp
    cmp %rdx, %r13
    cmovg %rbp, %r13
    cmovg %rbx, %rdx
    
    # 2-4
    mov %r12, %rbx
    mov %r14, %rbp
    cmp %r14, %r12
    cmovg %rbp, %r12
    cmovg %rbx, %r14
    
    # 3-5
    mov %r13, %rbx
    mov %r15, %rbp
    cmp %r15, %r13
    cmovg %rbp, %r13
    cmovg %rbx, %r15
    
    # 1-2 (again)
    mov %r11, %rbx
    mov %r12, %rbp
    cmp %r12, %r11
    cmovg %rbp, %r11
    cmovg %rbx, %r12
    
    # 3-4
    mov %r13, %rbx
    mov %r14, %rbp
    cmp %r14, %r13
    cmovg %rbp, %r13
    cmovg %rbx, %r14
    
    # 5-6 (again)
    mov %r15, %rbx
    mov %rax, %rbp
    cmp %rax, %r15
    cmovg %rbp, %r15
    cmovg %rbx, %rax
    
    # Store back
    mov %r10, (%r8)
    mov %r11, 8(%r8)
    mov %r12, 16(%r8)
    mov %r13, 24(%r8)
    mov %r14, 32(%r8)
    mov %r15, 40(%r8)
    mov %rax, 48(%r8)
    mov %rdx, 56(%r8)
    
    mov %r9, %rcx          # restore group counter
    dec %rcx
    add $64, %rsi
    jmp .Lloop_groups

.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
.size sort8, .-sort8
