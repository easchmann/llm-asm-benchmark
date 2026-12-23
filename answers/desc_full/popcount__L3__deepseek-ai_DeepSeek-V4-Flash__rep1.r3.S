.file "popcount.S"
.text
.globl popcount
.type popcount, @function

# void popcount(long n, const unsigned long *a, long *counts)
# rdi = n, rsi = a, rdx = counts
popcount:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp           # align stack to 16 bytes

    movq %rdi, %r12         # n
    movq %rsi, %r13         # a
    movq %rdx, %r14         # counts
    xorl %r15d, %r15d       # i = 0

    # Load masks
    vmovdqa .Lmask0(%rip), %ymm8    # 0x5555555555555555
    vmovdqa .Lmask1(%rip), %ymm9    # 0x3333333333333333
    vmovdqa .Lmask2(%rip), %ymm10   # 0x0f0f0f0f0f0f0f0f
    vmovdqa .Lmask3(%rip), %ymm11   # 0x00ff00ff00ff00ff
    vmovdqa .Lmask4(%rip), %ymm12   # 0x0000ffff0000ffff
    vmovdqa .Lmask5(%rip), %ymm13   # 0x00000000ffffffff

    # Process 4 at a time with AVX2
    movq %r12, %rax
    shrq $2, %rax           # number of 4-long chunks
    je .Lscalar

    # Main AVX2 loop: process 4 longs per iteration
    xorl %r15d, %r15d       # chunk index
.Lavx_loop:
    # Load 4 longs from a
    vmovdqu (%r13,%r15,8), %ymm0
    
    # Popcount: standard bit manipulation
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
    vmovdqu %ymm1, (%r14,%r15,8)

    incq %r15
    decl %eax
    jnz .Lavx_loop

    # Handle remainder (n % 4)
    movq %r12, %rax
    andq $3, %rax           # remainder after 4-chunks
    jz .Ldone

    # Scalar remainder: process 1 at a time
    movq %r15, %rcx         # chunk index
    shlq $3, %rcx           # byte offset = chunk_index * 8
    addq %rcx, %r13         # advance a
    addq %rcx, %r14         # advance counts
    movl %eax, %ecx         # remaining count

.Lscalar:
    testq %rcx, %rcx
    jz .Ldone
.Lscalar_loop:
    movq (%r13), %rax
    # Use popcnt instruction (count bits in %rax)
    popcntq %rax, %rbx
    movq %rbx, (%r14)
    addq $8, %r13
    addq $8, %r14
    decl %ecx
    jnz .Lscalar_loop

.Ldone:
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
.size popcount, .-popcount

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
