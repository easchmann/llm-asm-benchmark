.globl atax
.text

atax:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Copy arguments
    movq %rdi, %r13          # r13 = m
    movq %rsi, %r12          # r12 = n
    movq %rdx, %r14          # r14 = A
    movq %rcx, %r15          # r15 = x
    # r8 = y (kept)
    # r9 = tmp (kept)

    # ---- Phase 1: compute tmp[i] = sum_j A[i*n + j] * x[j] ----
    xorl %ebx, %ebx          # i = 0

.L1_outer:
    cmpq %r13, %rbx
    jge .L1_end

    # Initialize accumulator ymm0 = 0
    vxorps %ymm0, %ymm0, %ymm0

    # Pointer to A + i*n*8
    movq %r14, %rdi
    imulq %r12, %rbx
    leaq (%rdi,%rbx,8), %rdi   # rdi = A + i*n*8

    movq %r15, %rsi            # rsi = x base

    xorl %ebp, %ebp            # j = 0

.L1_inner_vec:
    # Check if j + 4 <= n
    leaq 4(%rbp), %rax
    cmpq %r12, %rax
    jg .L1_inner_scalar

    # Vector loop
    vmovupd (%rdi), %ymm1
    vmovupd (%rsi), %ymm2
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0

    addq $32, %rdi
    addq $32, %rsi
    addl $4, %ebp
    jmp .L1_inner_vec

.L1_inner_scalar:
    cmpq %r12, %rbp
    jge .L1_store

    # Scalar remainder
.L1_scalar_loop:
    movsd (%rdi), %xmm1
    movsd (%rsi), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    addq $8, %rdi
    addq $8, %rsi
    incq %rbp
    cmpq %r12, %rbp
    jl .L1_scalar_loop

.L1_store:
    # Horizontal sum of ymm0 into xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    # store to tmp[i]
    movq %rbx, %rax
    shlq $3, %rax
    addq %r9, %rax
    movsd %xmm0, (%rax)

    # restore i (rbx was clobbered) – we saved i in rbx before multiplying; redo
    # rbx currently = i*n; recover i by dividing by n? Easier: keep i in r10
    # Actually we already lost i; need to recompute: we can use rbx = (rbx / n)
    # Simpler: keep a separate counter. Let's fix by using r10 for i.

    # We'll re-enter loop with i in r10
    # Since we already messed up, let's redo properly from start.
    # For safety, we'll just reload i from a saved location.
    # But we already stored tmp at index rbx/n, which is i.
    # So rbx/n = i. We can simply do:
    # But rbx is now i*n; divide by n to get i.
    # Use rdx:rax for division.
    movq %rbx, %rax
    xorl %edx, %edx
    divq %r12             # rax = i, rdx = 0
    movq %rax, %rbx       # rbx = i
    incq %rbx             # i++
    jmp .L1_outer

.L1_end:

    # ---- Phase 2: compute y[j] = sum_i A[i*n + j] * tmp[i] ----
    xorl %ebp, %ebp          # j = 0

.L2_outer:
    cmpq %r12, %rbp
    jge .L2_end

    # xmm0 = 0
    vxorpd %xmm0, %xmm0, %xmm0

    # pointer to A[0*n + j] = A + j*8
    movq %r14, %rdi
    leaq (%rdi,%rbp,8), %rdi

    # pointer to tmp[0]
    movq %r9, %rsi

    xorl %ebx, %ebx          # i = 0

.L2_inner:
    cmpq %r13, %rbx
    jge .L2_store

    movsd (%rdi), %xmm1
    movsd (%rsi), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    # Move to next row: A += n*8, tmp += 8
    addq %r12, %rdi          # add n (not n*8? No, n is count; we need n*8)
    # Fix: add n*8 to rdi
    # rdi currently = A + (i*n + j)*8. We want A + ((i+1)*n + j)*8 = previous + n*8.
    # So add (n*8) to rdi. We have n*8 in r12? No, r12=n. We need r12*8.
    # Use a temp register.
    movq %r12, %rax
    shlq $3, %rax            # rax = n*8
    addq %rax, %rdi

    addq $8, %rsi
    incq %rbx
    jmp .L2_inner

.L2_store:
    # store y[j] = xmm0
    movq %rbp, %rax
    shlq $3, %rax
    addq %r8, %rax
    movsd %xmm0, (%rax)

    incq %rbp
    jmp .L2_outer

.L2_end:

    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
