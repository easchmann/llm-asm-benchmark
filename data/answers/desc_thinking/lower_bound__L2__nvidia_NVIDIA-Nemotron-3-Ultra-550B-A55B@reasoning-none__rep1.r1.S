.section .text
.balign 16
.globl lower_bound
.type lower_bound, @function
lower_bound:
    # rdi = n
    # rsi = sorted
    # rdx = q
    # rcx = keys
    # r8  = idx

    # Save callee-saved registers we will use
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r15     # n
    movq %rsi, %r14     # sorted
    movq %rdx, %r13     # q
    movq %rcx, %r12     # keys
    movq %r8,  %r11     # idx

    testq %r15, %r15
    jz .Ldone            # n==0 (should not happen per spec, but safe)

    # Check if n is small enough for the vectorized threshold logic (n < 8)
    cmpq $8, %r15
    jl .Lscalar_loop     # Jump to scalar loop if n < 8

    # n >= 8, use vectorized threshold processing
    movq %r15, %rax
    shrq $3, %rax        # n / 8
    imulq $8, %rax, %rbp # p = (n/8)*8, last aligned index
    movq %rbp, %r9       # save p

    # Load 8 thresholds into YMM register
    vmovdqu (%r14, %rbp, 8), %ymm0

    # Preload first 4 keys into YMM registers
    vmovdqu (%r12), %ymm1
    vmovdqu 32(%r12), %ymm2
    vmovdqu 64(%r12), %ymm3
    vmovdqu 96(%r12), %ymm4

    xorl %eax, %eax      # t = 0
    xorl %edx, %edx      # used = 0
    xorl %r10d, %r10d    # reg counter

.Lvec_loop_top:
    # Broadcast threshold t
    vmovq (%r14, %rax, 8), %xmm5
    vpbroadcastq %xmm5, %ymm5

    # Compare first 4 keys
    vpcmpgtq %ymm5, %ymm1, %ymm6
    vpcmpgtq %ymm5, %ymm2, %ymm7
    vpcmpgtq %ymm5, %ymm3, %ymm8
    vpcmpgtq %ymm5, %ymm4, %ymm9

    vmovmskps %ymm6, %esi
    vmovmskps %ymm7, %edi
    vmovmskps %ymm8, %ecx
    vmovmskps %ymm9, %r8d

    testl %esi, %esi
    jnz .Lfound_vec
    testl %edi, %edi
    jnz .Lfound_vec_2
    testl %ecx, %ecx
    jnz .Lfound_vec_3
    testl %r8d, %r8d
    jnz .Lfound_vec_4

    incq %rax            # t++
    addq $8, %rdx        # used += 8
    incb %r10b           # reg++

    cmpq $4, %r10
    jne .Lskip_reload

    # Reload next 4 keys
    leaq (%r12, %rdx, 8), %rsi
    vmovdqu (%rsi), %ymm1
    vmovdqu 32(%rsi), %ymm2
    vmovdqu 64(%rsi), %ymm3
    vmovdqu 96(%rsi), %ymm4
    xorl %r10d, %r10d

.Lskip_reload:
    cmpq %rbp, %rax
    jne .Lvec_loop_top

    # Process remaining keys with last threshold
    movq %rbp, %rax
    vmovq (%r14, %rax, 8), %xmm5
    vpbroadcastq %xmm5, %ymm5

.Lvec_loop_last:
    vpcmpgtq %ymm5, %ymm1, %ymm6
    vpcmpgtq %ymm5, %ymm2, %ymm7
    vpcmpgtq %ymm5, %ymm3, %ymm8
    vpcmpgtq %ymm5, %ymm4, %ymm9

    vmovmskps %ymm6, %esi
    vmovmskps %ymm7, %edi
    vmovmskps %ymm8, %ecx
    vmovmskps %ymm9, %r8d

    testl %esi, %esi
    jnz .Lfound_vec
    testl %edi, %edi
    jnz .Lfound_vec_2
    testl %ecx, %ecx
    jnz .Lfound_vec_3
    testl %r8d, %r8d
    jnz .Lfound_vec_4

    addq $8, %rdx
    incb %r10b

    cmpq $4, %r10
    jne .Lskip_reload_last

    leaq (%r12, %rdx, 8), %rsi
    vmovdqu (%rsi), %ymm1
    vmovdqu 32(%rsi), %ymm2
    vmovdqu 64(%rsi), %ymm3
    vmovdqu 96(%rsi), %ymm4
    xorl %r10d, %r10d

.Lskip_reload_last:
    cmpq %r13, %rdx
    jne .Lvec_loop_last

    # All keys processed, all >= last threshold
    movq %r15, %rax
    movq %r13, %rcx
    movq %r11, %rdi
    rep stosq
    jmp .Ldone

# Found in first key block
.Lfound_vec:
    movq %r9, %rdi
    movq %rdx, %rsi
    bsfq %rsi, %rcx
    shlq $3, %rcx
    leaq (%rdx, %rcx, 1), %rdx
    movq %rax, %rcx
    rep stosq
    cmpq %r13, %rdx
    je .Ldone
    xorl %eax, %eax
    xorl %r10d, %r10d
    jmp .Lvec_loop_top

# Found in second key block
.Lfound_vec_2:
    movq %r9, %rdi
    leaq 4(%rdx), %rsi
    bsfq %rsi, %rcx
    shlq $3, %rcx
    leaq 4(%rdx, %rcx, 1), %rdx
    movq %rax, %rcx
    rep stosq
    cmpq %r13, %rdx
    je .Ldone
    xorl %eax, %eax
    xorl %r10d, %r10d
    jmp .Lvec_loop_top

# Found in third key block
.Lfound_vec_3:
    movq %r9, %rdi
    leaq 8(%rdx), %rsi
    bsfq %rsi, %rcx
    shlq $3, %rcx
    leaq 8(%rdx, %rcx, 1), %rdx
    movq %rax, %rcx
    rep stosq
    cmpq %r13, %rdx
    je .Ldone
    xorl %eax, %eax
    xorl %r10d, %r10d
    jmp .Lvec_loop_top

# Found in fourth key block
.Lfound_vec_4:
    movq %r9, %rdi
    leaq 12(%rdx), %rsi
    bsfq %rsi, %rcx
    shlq $3, %rcx
    leaq 12(%rdx, %rcx, 1), %rdx
    movq %rax, %rcx
    rep stosq
    cmpq %r13, %rdx
    je .Ldone
    xorl %eax, %eax
    xorl %r10d, %r10d
    jmp .Lvec_loop_top

# Scalar fallback for small n (n < 8)
.Lscalar_loop:
    xorl %eax, %eax      # t = 0
    xorl %edx, %edx      # used = 0
    jmp .Lscalar_check

.Lscalar_loop_body:
    movq (%r12, %rdx, 8), %rcx
    cmpq (%r14, %rax, 8), %rcx
    jge .Lscalar_found
    incq %rax
    cmpq %r15, %rax
    jne .Lscalar_loop_body
    # Key >= all thresholds
    movq %r15, (%r11, %rdx, 8)
    incq %rdx
    cmpq %r13, %rdx
    je .Ldone
    xorl %eax, %eax
    jmp .Lscalar_check

.Lscalar_found:
    movq %rax, (%r11, %rdx, 8)
    incq %rdx
    cmpq %r13, %rdx
    je .Ldone

.Lscalar_check:
    cmpq %r13, %rdx
    jne .Lscalar_loop_body

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size lower_bound, .-lower_bound
