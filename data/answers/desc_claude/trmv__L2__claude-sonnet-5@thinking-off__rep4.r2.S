.globl trmv
.text
trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    testq %rdi, %rdi
    jle .Ldone

    pushq %r12

    movq %rcx, %r12         # save y pointer
    xorq %r8, %r8          # i = 0
.Lrow_loop:
    cmpq %rdi, %r8
    jge .Lend

    vxorpd %xmm0, %xmm0, %xmm0   # scalar accumulator
    vxorpd %ymm1, %ymm1, %ymm1   # vector accumulator (4 doubles)

    # row pointer: L + i*n
    movq %r8, %rax
    imulq %rdi, %rax
    leaq (%rsi,%rax,8), %r9      # r9 = &L[i*n]

    # j loop from 0 to i inclusive, count = i+1
    leaq 1(%r8), %r10            # r10 = i+1 = count
    xorq %r11, %r11              # j = 0

    movq %r10, %rax
    andq $-4, %rax                # rax = count rounded down to multiple of 4
    cmpq $4, %r10
    jl .Lscalar_tail

.Lvec_loop:
    cmpq %rax, %r11
    jge .Lscalar_tail
    vmovupd (%r9,%r11,8), %ymm2      # L[i, j..j+3]
    vmovupd (%rdx,%r11,8), %ymm3     # x[j..j+3]
    vfmadd231pd %ymm3, %ymm2, %ymm1
    addq $4, %r11
    jmp .Lvec_loop

.Lscalar_tail:
    cmpq %r10, %r11
    jge .Lreduce
    vmovsd (%r9,%r11,8), %xmm2
    vmovsd (%rdx,%r11,8), %xmm3
    vfmadd231sd %xmm3, %xmm2, %xmm0
    incq %r11
    jmp .Lscalar_tail

.Lreduce:
    # horizontal sum of ymm1 into xmm0's accumulation
    vextractf128 $1, %ymm1, %xmm4
    vaddpd %xmm4, %xmm1, %xmm4       # xmm4 = low128 + high128 (2 doubles)
    vhaddpd %xmm4, %xmm4, %xmm4      # xmm4[0] = sum of 2 doubles
    vaddsd %xmm4, %xmm0, %xmm0

    vmovsd %xmm0, (%r12,%r8,8)

    incq %r8
    jmp .Lrow_loop

.Lend:
    popq %r12
.Ldone:
    vzeroupper
    ret
