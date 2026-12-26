    .text
    .globl bicg
    .type bicg, @function
bicg:
    # Prologue
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments in callee-saved registers
    movq %rdi, %rbx      # m
    movq %rsi, %r12      # n
    movq %rdx, %r13      # A
    movq %rcx, %r14      # s
    movq %r8,  %r15      # q
    movq %r9,  %r11      # p
    movq 16(%rbp), %r10  # r   (first stack argument)

    # Initialize running pointers
    movq %r13, %rdx      # A pointer (will advance row by row)
    movq %r15, %r9       # q pointer
    movq %r12, %rcx      # row counter = n

    testq %rcx, %rcx
    jz    .Ldone

    # Zero the s array (output only, must be initialized to 0)
    movq %rbx, %rax
    movq %r14, %rdi
    vxorpd %ymm0, %ymm0, %ymm0
    shrq $2, %rax
    testq %rax, %rax
    jz  .Lzero_rem
.Lzero_vec_loop:
    vmovupd %ymm0, (%rdi)
    addq $32, %rdi
    decq %rax
    jnz  .Lzero_vec_loop
.Lzero_rem:
    movq %rbx, %rax
    andq $3, %rax
    testq %rax, %rax
    jz  .Lzero_done
.Lzero_rem_loop:
    vmovsd %xmm0, (%rdi)
    addq $8, %rdi
    decq %rax
    jnz  .Lzero_rem_loop
.Lzero_done:

.Lrow_loop:
    # Reset p and s pointers for this row
    movq %r11, %rsi      # p pointer
    movq %r14, %r8       # s pointer

    # Zero accumulators
    vxorpd %ymm4, %ymm4, %ymm4   # vector accumulator for q
    vxorpd %xmm7, %xmm7, %xmm7   # scalar accumulator for remainder

    # Vector loop count = m / 4
    movq %rbx, %rax
    shrq $2, %rax
    testq %rax, %rax
    jz    .Lrem_start

    movq %rax, %rdi      # vector loop counter

.Lvec_loop:
    # Load a[0..3] and p[0..3]
    vmovupd (%rdx), %ymm0
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm5   # prod = a*p
    vaddpd  %ymm5, %ymm4, %ymm4   # acc += prod

    # Broadcast r[j]
    vbroadcastsd (%r10), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm6   # a*r[j]

    # Update s[i..i+3]
    vmovupd (%r8), %ymm2
    vaddpd  %ymm2, %ymm6, %ymm2
    vmovupd %ymm2, (%r8)

    # Advance pointers by 4 doubles (32 bytes)
    addq $32, %rdx
    addq $32, %rsi
    addq $32, %r8
    decq %rdi
    jnz  .Lvec_loop

.Lrem_start:
    # Remainder = m % 4
    movq %rbx, %rax
    andq $3, %rax
    testq %rax, %rax
    jz   .Lrow_done

.Lrem_loop:
    # Scalar processing
    vmovsd (%rdx), %xmm0    # a
    vmovsd (%rsi), %xmm1    # p
    vmulsd %xmm1, %xmm0, %xmm5   # prod
    vaddsd %xmm5, %xmm7, %xmm7   # remainder_sum += prod

    vmovsd (%r10), %xmm3    # r[j]
    vmulsd %xmm0, %xmm3, %xmm6   # a*r[j]
    vmovsd (%r8), %xmm2
    vaddsd %xmm2, %xmm6, %xmm2
    vmovsd %xmm2, (%r8)

    addq $8, %rdx
    addq $8, %rsi
    addq $8, %r8
    decq %rax
    jnz  .Lrem_loop

.Lrow_done:
    # Horizontal sum of ymm4 to obtain q[j]
    vextractf128 $1, %ymm4, %xmm1   # high 128 bits
    vaddpd %xmm4, %xmm1, %xmm0      # [s0+s2, s1+s3]
    vpermilpd $1, %xmm0, %xmm1      # [s1+s3, s0+s2]
    vaddsd %xmm1, %xmm0, %xmm0      # sum of four lanes
    vaddsd %xmm7, %xmm0, %xmm0      # add remainder scalar

    vmovsd %xmm0, (%r9)             # q[j] = sum
    addq $8, %r9

    addq $8, %r10                   # r pointer++

    # rdx now points to the next row (already advanced through all m elements)
    decq %rcx
    jnz  .Lrow_loop

.Ldone:
    vzeroupper
    # Epilogue
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size bicg, .-bicg
