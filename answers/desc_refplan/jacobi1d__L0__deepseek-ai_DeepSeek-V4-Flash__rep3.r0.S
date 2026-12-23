.globl jacobi1d
.section .rodata
.align 32
.LC0:
    .double 3.0, 3.0, 3.0, 3.0

.text
jacobi1d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    # We will use rdi as half-step counter = 2 * tsteps
    shlq $1, %rdi          # rdi = 2 * tsteps (half-steps)

    # Load constant 3.0 into ymm2
    vbroadcastsd .LC0(%rip), %ymm2

    # Set r8 = 1 + ((n - 2) & -4)  -- end of vector part (i < r8)
    movq %rsi, %rax
    subq $2, %rax          # n-2
    andq $-4, %rax         # round down to multiple of 4
    addq $1, %rax
    movq %rax, %r8

    # r9 = n - 1  (end of interior, exclusive)
    leaq -1(%rsi), %r9

.Lhalf_loop:
    testq %rdi, %rdi
    jle .Ldone

    # Vector part: for i = 1; i < r8; i += 4
    movq $1, %rax          # i = 1

.Lvector:
    cmpq %r8, %rax
    jge .Lscalar_start

    # Load three overlapping vectors from rdx (source)
    leaq -8(%rdx, %rax, 8), %r10   # &src[i-1]
    vmovupd (%r10), %ymm0          # ymm0 = src[i-1..i+2]
    vmovupd (%rdx, %rax, 8), %ymm1 # ymm1 = src[i..i+3]
    vaddpd %ymm1, %ymm0, %ymm0     # ymm0 = src[i-1] + src[i]
    leaq 8(%rdx, %rax, 8), %r10    # &src[i+1]
    vmovupd (%r10), %ymm1          # ymm1 = src[i+1..i+4]
    vaddpd %ymm1, %ymm0, %ymm0     # ymm0 = sum of three
    vdivpd %ymm2, %ymm0, %ymm0     # divide by 3.0

    # Store to dst + i*8
    vmovupd %ymm0, (%rcx, %rax, 8)

    addq $4, %rax
    jmp .Lvector

.Lscalar_start:
    movq %rax, %rax        # (no-op, just clarity)

.Lscalar:
    cmpq %r9, %rax
    jge .Lswap_done

    # Scalar: dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0
    movsd -8(%rdx, %rax, 8), %xmm0
    addsd (%rdx, %rax, 8), %xmm0
    addsd 8(%rdx, %rax, 8), %xmm0
    divsd %xmm2, %xmm0     # xmm2 low 64 bits is 3.0
    movsd %xmm0, (%rcx, %rax, 8)

    incq %rax
    jmp .Lscalar

.Lswap_done:
    # Swap source/destination pointers
    xchgq %rdx, %rcx

    # Decrement half-step counter
    decq %rdi
    jmp .Lhalf_loop

.Ldone:
    vzeroupper
    ret
