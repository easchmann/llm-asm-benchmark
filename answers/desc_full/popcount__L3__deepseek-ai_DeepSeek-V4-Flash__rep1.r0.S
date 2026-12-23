.file "popcount.S"
.text
.globl popcount
.type popcount, @function

# void popcount(long n, const unsigned long *a, long *counts)
# rdi = n, rsi = a, rdx = counts
popcount:
    # Save callee-saved registers we use
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp           # align stack (not strictly needed)

    # Prepare constants
    vmovdqa .Lmask0(%rip), %ymm8    # 0x5555555555555555
    vmovdqa .Lmask1(%rip), %ymm9    # 0x3333333333333333
    vmovdqa .Lmask2(%rip), %ymm10   # 0x0f0f0f0f0f0f0f0f
    vmovdqa .Lmask3(%rip), %ymm11   # 0x00ff00ff00ff00ff
    vmovdqa .Lmask4(%rip), %ymm12   # 0x0000ffff0000ffff
    vmovdqa .Lmask5(%rip), %ymm13   # 0x00000000ffffffff

    # n in rdi, a in rsi, counts in rdx
    movq %rdi, %r12         # keep n in r12
    xorq %r13, %r13         # i = 0

    # Process 4 at a time with AVX2 (8 64-bit per loop? Actually 4 per AVX2)
    # We'll do unrolled processing: each ymm holds 4 longs.
    movq %r12, %rax
    shrq $2, %rax           # number of 4-long chunks
    je .Lscalar

    # Main AVX2 loop: process 4 longs (one ymm) per iteration
    xorq %r14, %r14         # chunk index
.Lavx_loop:
    # Load 4 longs from a
    vmovdqu (%rsi,%r14,8), %ymm0
    # Popcount algorithm: standard bit manipulation
    vmovdqa %ymm0, %ymm1
    vpsrlq $1, %ymm0, %ymm2
    vpand %ymm8, %ymm2, %ymm2
    vpsubq %ymm2, %ymm1, %ymm1

    vmovdqa %ymm1, %ymm2
    vpsrlq $2, %ymm1, %ymm3
    vpand %ymm9, %ymm3, %ymm3
    vpand %ymm9, %ymm2, %ymm2
    vpaddq %ymm2, %ymm3, %ymm1

    vmovdqa %ymm1, %ymm2
    vpsrlq $4, %ymm1, %ymm3
    vpaddq %ymm2, %ymm3, %ymm1
    vpand %ymm10, %ymm1, %ymm1

    # Horizontal add within each 64-bit lane
    vmovdqa %ymm1, %ymm2
    vpsrlq $8, %ymm1, %ymm3
    vpaddq %ymm2, %ymm3, %ymm1
    vpand %ymm11, %ymm1, %ymm1

    vmovdqa %ymm1, %ymm2
    vpsrlq $16, %ymm1, %ymm3
    vpaddq %ymm2, %ymm3, %ymm1
    vpand %ymm12, %ymm1, %ymm1

    vmovdqa %ymm1, %ymm2
    vpsrlq $32, %ymm1, %ymm3
    vpaddq %ymm2, %ymm3, %ymm1
    vpand %ymm13, %ymm1, %ymm1

    # Store result
    vmovdqu %ymm1, (%rdx,%r14,8)

    incq %r14
    decl %eax
    jnz .Lavx_loop

    # Handle remainder (n % 4)
    movq %r12, %rax
    andq $3, %rax           # remainder after 4-chunks
    jz .Ldone

    # Scalar remainder: process 1 at a time
    shlq $3, %r14           # byte offset for chunk pointer (r14*8)
    addq %r14, %rsi         # advance a
    addq %r14, %rdx         # advance counts
    movl %eax, %ecx         # remaining count

.Lscalar:
    testq %rcx, %rcx
    jz .Ldone
.Lscalar_loop:
    movq (%rsi), %rax
    # popcnt using bsf/bsr? Use the standard bit counting:
    xorl %ebx, %ebx
.Lbit_loop:
    testq %rax, %rax
    jz .Lbit_done
    # count the lowest set bit
    bsfq %rax, %rcx         # find position of lowest set bit
    incq %rbx
    # clear that bit
    movq $1, %rdi
    shlq %cl, %rdi
    xorq %rdi, %rax
    jmp .Lbit_loop
.Lbit_done:
    movq %rbx, (%rdx)
    addq $8, %rsi
    addq $8, %rdx
    decl %ecx
    jnz .Lscalar_loop

.Ldone:
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.section .rodata
.align 32
.Lmask0:
    .quad 0x5555555555555555
    .quad 0x5555555555555555
    .quad 0x5555555555555555
    .quad 0x5555555555555555
.Lmask1:
    .quad 0x3333333333333333
    .quad 0x3333333333333333
    .quad 0x3333333333333333
    .quad 0x3333333333333333
.Lmask2:
    .quad 0x0f0f0f0f0f0f0f0f
    .quad 0x0f0f0f0f0f0f0f0f
    .quad 0x0f0f0f0f0f0f0f0f
    .quad 0x0f0f0f0f0f0f0f0f
.Lmask3:
    .quad 0x00ff00ff00ff00ff
    .quad 0x00ff00ff00ff00ff
    .quad 0x00ff00ff00ff00ff
    .quad 0x00ff00ff00ff00ff
.Lmask4:
    .quad 0x0000ffff0000ffff
    .quad 0x0000ffff0000ffff
    .quad 0x0000ffff0000ffff
    .quad 0x0000ffff0000ffff
.Lmask5:
    .quad 0x00000000ffffffff
    .quad 0x00000000ffffffff
    .quad 0x00000000ffffffff
    .quad 0x00000000ffffffff
.size popcount, .-popcount
