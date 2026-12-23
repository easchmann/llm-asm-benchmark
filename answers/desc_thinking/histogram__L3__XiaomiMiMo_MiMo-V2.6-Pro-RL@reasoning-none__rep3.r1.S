    .text
    .globl histogram
    .type histogram, @function
    .p2align 4
histogram:
    # Arguments: n (rdi), data (rsi), nbins (rdx), hist (rcx)

    # Zero out hist[0..nbins-1]
    testq %rdx, %rdx
    jle .Ldone_init

    movq %rdx, %r10          # r10 = nbins
    xorq %rax, %rax          # i = 0

    # Try AVX2 zeroing for 4 qwords at a time if nbins >= 4
    cmpq $4, %r10
    jb .Lscalar_zero

    vpxor %ymm0, %ymm0, %ymm0

.Lvec_zero:
    movq %r10, %r11
    subq %rax, %r11
    cmpq $4, %r11
    jb .Lvec_zero_tail

    vmovdqu %ymm0, (%rcx, %rax, 8)
    addq $4, %rax
    cmpq %r10, %rax
    jb .Lvec_zero

.Lvec_zero_tail:
    # scalar tail
    cmpq %r10, %rax
    jae .Ldone_init

.Lvec_zero_tail_loop:
    movq $0, (%rcx, %rax, 8)
    incq %rax
    cmpq %r10, %rax
    jb .Lvec_zero_tail_loop
    jmp .Ldone_init

.Lscalar_zero:
    xorq %rax, %rax
.Lscalar_zero_loop:
    movq $0, (%rcx, %rax, 8)
    incq %rax
    cmpq %r10, %rax
    jb .Lscalar_zero_loop

.Ldone_init:

    # Now histogram: iterate over data[0..n-1]
    testq %rdi, %rdi
    jle .Ldone

    xorq %rax, %rax          # i = 0

.Lloop:
    movq (%rsi, %rax, 8), %r11   # r11 = data[i]
    incq (%rcx, %r11, 8)         # hist[data[i]]++
    incq %rax
    cmpq %rdi, %rax
    jb .Lloop

.Ldone:
    vzeroupper
    ret

    .size histogram, .-histogram
