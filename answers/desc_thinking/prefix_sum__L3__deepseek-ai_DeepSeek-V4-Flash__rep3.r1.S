.globl prefix_sum
.text

# void prefix_sum(long n, const long *a, long *out)
# rdi = n, rsi = a, rdx = out

prefix_sum:
    pushq %rbx
    pushq %r12
    pushq %r13

    xorl %r8d, %r8d              # running scalar sum = 0
    movq %rdi, %r13              # remaining count = n
    movq %rsi, %rbx              # current a pointer
    movq %rdx, %r12              # current out pointer

    # Check if n >= 8 for vector path
    cmpq $8, %rdi
    jl  .Lscalar_only

    # ---------- Vectorized AVX2 path for n >= 8 ----------
    movq %rdi, %r11              # copy n
    sarq $3, %r11                # vector count = n / 8
    salq $3, %r11                # bytes covered by vectors
    addq %rsi, %r11              # a + vector_bytes (end of vector processing)

    vpxor %ymm0, %ymm0, %ymm0    # carry = 0 (8 x 64-bit)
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
    cmpq %r11, %rbx
    jne .Lvector_loop

    # Extract scalar carry = element 7 (which is sum so far)
    vmovq %xmm0, %r8             # lower 64 bits of element 7

    # ---------- Scalar tail for remaining n % 8 ----------
    movq %rbx, %rsi              # a pointer = rbx
    movq %r12, %rdx              # out pointer = r12
    movq %rdi, %r13              # original n
    subq %r11, %r13              # remaining = n - vector_count*8 (scalar count)
    subq %rsi, %r13              # adjust for already processed offset
    addq %rsi, %r13              # normalize: remaining = original n - vector_count*8
    movq %rdi, %rcx              # save original n
    subq %r11, %rcx              # n - vector_count*8 = remaining scalar count
    movq %rcx, %r13              # remaining count

.Lscalar_loop:
    cmpq $0, %r13
    je .Ldone
    movq (%rsi), %rax
    addq %r8, %rax
    movq %rax, (%rdx)
    movq %rax, %r8               # update running sum
    addq $8, %rsi
    addq $8, %rdx
    decq %r13
    jmp .Lscalar_loop

.Ldone:
    vzeroupper
    popq %r13
    popq %r12
    popq %rbx
    ret

# Simple scalar path for n < 8
.Lscalar_only:
    xorl %r8d, %r8d
    movq %rdi, %r13              # remaining = n
    movq %rsi, %rbx
    movq %rdx, %r12
    jmp .Lscalar_loop
