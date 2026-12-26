.globl prefix_sum
.text

# void prefix_sum(long n, const long *a, long *out)
# rdi = n, rsi = a, rdx = out

prefix_sum:
    pushq %rbx
    pushq %r12
    pushq %r13

    xorl %r8d, %r8d              # running scalar sum = 0
    
    # Check if n >= 8 for vector path
    cmpq $8, %rdi
    jl  .Lscalar_only

    # ---------- Vectorized AVX2 path for n >= 8 ----------
    movq %rdi, %r11              # copy n
    movq %rdi, %r13              # save n for remainder
    andq $7, %r13                # n % 8 (remainder count)
    sarq $3, %r11                # vector count = n / 8
    
    vpxor %ymm0, %ymm0, %ymm0    # carry = 0
    movq %rsi, %rbx              # current a pointer
    movq %rdx, %r12              # current out pointer

.Lvector_loop:
    vmovdqu (%rbx), %ymm1
    vpaddq %ymm0, %ymm1, %ymm2   # current + carry
    vmovdqu %ymm2, (%r12)

    # Update carry: broadcast element 7 of ymm2
    vpermq $0xFF, %ymm2, %ymm0   # ymm0 = all copies of element 7

    addq $32, %rbx
    addq $32, %r12
    decq %r11
    jnz .Lvector_loop

    # Extract scalar carry = element 7 (sum after all vectors)
    vmovq %xmm0, %r8             # lower 64 bits of element 7

    # Handle remainder (r13 elements)
    testq %r13, %r13
    je .Ldone

.Lscalar_loop:
    movq (%rbx), %rax
    addq %r8, %rax
    movq %rax, (%r12)
    movq %rax, %r8               # update running sum
    addq $8, %rbx
    addq $8, %r12
    decq %r13
    jnz .Lscalar_loop
    jmp .Ldone

# Simple scalar path for n < 8
.Lscalar_only:
    movq %rdi, %r13              # remaining = n
    movq %rsi, %rbx
    movq %rdx, %r12

.Lscalar_only_loop:
    testq %r13, %r13
    je .Ldone
    movq (%rbx), %rax
    addq %r8, %rax
    movq %rax, (%r12)
    movq %rax, %r8
    addq $8, %rbx
    addq $8, %r12
    decq %r13
    jmp .Lscalar_only_loop

.Ldone:
    vzeroupper
    popq %r13
    popq %r12
    popq %rbx
    ret
