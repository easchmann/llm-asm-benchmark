.globl prefix_sum
.text

# void prefix_sum(long n, const long *a, long *out)
# rdi = n, rsi = a, rdx = out

prefix_sum:
    pushq %rbx
    pushq %r12

    xorl %r8d, %r8d              # running scalar sum = 0
    
    # Check if n >= 8 for vector path
    cmpq $8, %rdi
    jl  .Lscalar_only

    # ---------- Vectorized AVX2 path for n >= 8 ----------
    movq %rdi, %r11              # copy n
    movq %r11, %rax              # save n
    sarq $3, %r11                # vector count = n / 8
    salq $3, %r11                # bytes covered by vectors
    
    vpxor %ymm0, %ymm0, %ymm0    # carry = 0 (8 x 64-bit)
    movq %rsi, %rbx              # current a pointer
    movq %rdx, %r12              # current out pointer
    movq %r11, %rcx              # bytes to process in vectors
    addq %rsi, %rcx              # end of vector range

.Lvector_loop:
    vmovdqu (%rbx), %ymm1
    vpaddq %ymm0, %ymm1, %ymm2   # current + carry
    vmovdqu %ymm2, (%r12)

    # Update carry: broadcast element 7 of ymm2
    vpermq $0xFF, %ymm2, %ymm0   # ymm0 = all copies of element 7

    addq $32, %rbx
    addq $32, %r12
    cmpq %rcx, %rbx
    jne .Lvector_loop

    # Extract scalar carry = element 7 (which is sum so far)
    vmovq %xmm0, %r8             # lower 64 bits of element 7

    # Calculate remaining scalar count = n - (n/8)*8
    movq %rax, %r13              # original n
    andq $7, %r13                # n % 8

    # Pointers rbx and r12 already point to the right position after vectors
    # rbx points to next a element, r12 points to next out element

.Lscalar_loop:
    cmpq $0, %r13
    je .Ldone
    movq (%rbx), %rax
    addq %r8, %rax
    movq %rax, (%r12)
    movq %rax, %r8               # update running sum
    addq $8, %rbx
    addq $8, %r12
    decq %r13
    jmp .Lscalar_loop

.Ldone:
    vzeroupper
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
