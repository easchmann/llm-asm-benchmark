    .text
    .globl bicg
    .type bicg, @function

bicg:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Load arguments
    movq %rdi, %rbx          # m
    movq %rsi, %r12          # n
    movq %rdx, %r13          # A
    movq %rcx, %r14          # s
    movq %r8, %r10           # q
    movq %r9, %r15           # p
    movq 48(%rsp), %r11      # r (after 5 pushes: 8 + 5*8 = 48)

    # Zero out s[0..m-1]
    xorl %eax, %eax
.Lzero_s:
    movq $0, (%r14,%rax,8)
    incq %rax
    cmpq %rbx, %rax
    jl .Lzero_s

    # Outer loop: i = 0 .. n-1
    xorq %r8, %r8            # i = 0
    movq %r13, %rdx          # row_ptr = A base

.Louter:
    cmpq %r12, %r8
    jge .Ldone

    # Load r[i] and broadcast into ymm0
    movsd (%r11,%r8,8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # Initialize dot-product accumulator ymm6 = 0
    vxorpd %ymm6, %ymm6, %ymm6

    # Vector loop: process 4 columns at a time
    xorq %r9, %r9            # j = 0
    movq %rbx, %rax          # rax = m (for comparison)
.Lvector:
    leaq 4(%r9), %rcx        # rcx = j+4
    cmpq %rax, %rcx
    jg .Lvector_end

    # Load A[i][j..j+3] -> ymm1
    vmovupd (%rdx,%r9,8), %ymm1
    # Load p[j..j+3] -> ymm2
    vmovupd (%r15,%r9,8), %ymm2
    # dot_partial = A * p
    vmulpd %ymm1, %ymm2, %ymm3
    vaddpd %ymm3, %ymm6, %ymm6

    # s update: ymm4 = r[i] * A
    vmulpd %ymm0, %ymm1, %ymm4
    vmovupd (%r14,%r9,8), %ymm5
    vaddpd %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r14,%r9,8)

    addq $4, %r9
    jmp .Lvector

.Lvector_end:
    # Reduce ymm6 to scalar and store to q[i]
    vextractf128 $1, %ymm6, %xmm5
    vaddpd %xmm5, %xmm6, %xmm6
    vpermilpd $1, %xmm6, %xmm7
    vaddsd %xmm7, %xmm6, %xmm6
    movsd %xmm6, (%r10,%r8,8)

    # Scalar tail: handle remaining columns j = r9 .. m-1
.Ltail:
    cmpq %rbx, %r9
    jge .Lrow_done

    # load a = A[i][j]
    movsd (%rdx,%r9,8), %xmm1
    # q[i] += a * p[j]
    movsd (%r15,%r9,8), %xmm2
    mulsd %xmm2, %xmm1
    movsd (%r10,%r8,8), %xmm3
    addsd %xmm1, %xmm3
    movsd %xmm3, (%r10,%r8,8)

    # s[j] += r[i] * a
    movsd (%rdx,%r9,8), %xmm4          # reload a (since xmm1 was modified)
    mulsd %xmm0, %xmm4                 # r[i] * a
    movsd (%r14,%r9,8), %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, (%r14,%r9,8)

    incq %r9
    jmp .Ltail

.Lrow_done:
    # Advance row_ptr by m*8 bytes
    movq %rbx, %rax
    shlq $3, %rax
    addq %rax, %rdx

    incq %r8
    jmp .Louter

.Ldone:
    # Restore callee-saved registers and return
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.size bicg, .-bicg
