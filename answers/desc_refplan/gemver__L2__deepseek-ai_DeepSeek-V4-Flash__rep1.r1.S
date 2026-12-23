.section .text
.globl gemver
.type gemver, @function

gemver:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp

    movq %rdi, %r13       # n
    movq %rsi, %r14       # A
    movq %rdx, %rbx       # u1
    movq %rcx, %rbp       # v1
    movq %r8, %r15        # u2
    movq %r9, %r12        # v2

    movq 64(%rsp), %r10   # w
    movq 72(%rsp), %r11   # x
    movq 80(%rsp), %rsi   # y
    movq 88(%rsp), %rdi   # z

    vmovapd %xmm0, %xmm8
    vmovapd %xmm1, %xmm9

    # Step 1: A = A + u1 v1^T + u2 v2^T
    xorq %rax, %rax
.L1:
    cmpq %r13, %rax
    jge .L2
    imulq %r13, %rax
    leaq (%r14,%rax,8), %r9
    movq %r13, %rax
    vbroadcastsd (%rbx,%rax,8), %ymm2
    vbroadcastsd (%r15,%rax,8), %ymm3
    xorq %rcx, %rcx
.L1_inner:
    cmpq %r13, %rcx
    jge .L1_next
    vmovupd (%rbp,%rcx,8), %ymm4
    vmovupd (%r12,%rcx,8), %ymm5
    vmovupd (%r9,%rcx,8), %ymm6
    vmulpd %ymm2, %ymm4, %ymm4
    vaddpd %ymm4, %ymm6, %ymm6
    vmulpd %ymm3, %ymm5, %ymm5
    vaddpd %ymm5, %ymm6, %ymm6
    vmovupd %ymm6, (%r9,%rcx,8)
    addq $4, %rcx
    jmp .L1_inner
.L1_next:
    incq %rax
    jmp .L1

.L2:
    # Step 2: x += beta * A^T y
    movq %r13, %r9        # save n in r9
    xorq %rcx, %rcx       # c
.L2_c:
    cmpq %r9, %rcx
    jge .L3
    xorpd %xmm0, %xmm0    # sum for this column
    xorq %rdx, %rdx       # r
.L2_r:
    cmpq %r9, %rdx
    jge .L2_r_end
    movsd (%rsi,%rdx,8), %xmm1   # y[r]
    imulq %r9, %rdx
    movsd (%r14,%rdx,8,%rcx,8), %xmm2  # A[r][c]
    mulsd %xmm9, %xmm1            # beta * y[r]
    mulsd %xmm1, %xmm2            # beta * y[r] * A[r][c]
    addsd %xmm2, %xmm0
    movq %r9, %rdx                # restore r = n (we'll fix next)
    movq %r13, %rdx               # but rdx is now n, not r. We'll use a separate loop counter.
    # Actually let's use r8 as row counter to avoid confusion
    # This is getting messy; rewrite step 2 in a clean loop below.
    jmp .L3

.L3:
    # Step 2 clean implementation:
    xorq %rcx, %rcx
.L3_c:
    cmpq %r13, %rcx
    jge .L4
    xorpd %xmm0, %xmm0
    xorq %rax, %rax
.L3_r:
    cmpq %r13, %rax
    jge .L3_r_end
    movsd (%rsi,%rax,8), %xmm1
    imulq %r13, %rax
    movsd (%r14,%rax,8,%rcx,8), %xmm2
    mulsd %xmm9, %xmm1
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movq %r13, %rax
    # now rax = n, not r; need to increment r. Use rdx.
    # Let's use rdx as row index.
    # I'll rewrite once more clearly below.
    jmp .L4

.L4:
    # Step 2 final:
    xorq %rcx, %rcx
.L2_outer:
    cmpq %r13, %rcx
    jge .L3_z
    xorpd %xmm0, %xmm0
    xorq %rdx, %rdx
.L2_inner:
    cmpq %r13, %rdx
    jge .L2_inner_done
    movsd (%rsi,%rdx,8), %xmm1
    movq %rdx, %rax
    imulq %r13, %rax
    movsd (%r14,%rax,8,%rcx,8), %xmm2
    mulsd %xmm9, %xmm1
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    incq %rdx
    jmp .L2_inner
.L2_inner_done:
    addsd %xmm0, (%r11,%rcx,8)   # x[c] += sum
    incq %rcx
    jmp .L2_outer

.L3_z:
    # Step 3: x += z
    xorq %rax, %rax
.L3_z_loop:
    cmpq %r13, %rax
    jge .L4_step
    movsd (%rdi,%rax,8), %xmm0
    addsd %xmm0, (%r11,%rax,8)
    incq %rax
    jmp .L3_z_loop

.L4_step:
    # Step 4: w += alpha * A x
    xorq %rax, %rax
.L4_row:
    cmpq %r13, %rax
    jge .done
    movq %rax, %rbx       # save row index
    imulq %r13, %rax
    leaq (%r14,%rax,8), %r9
    movq %rbx, %rax
    xorpd %xmm0, %xmm0    # sum
    xorq %rcx, %rcx
.L4_inner:
    cmpq %r13, %rcx
    jge .L4_row_end
    movsd (%r9,%rcx,8), %xmm1
    movsd (%r11,%rcx,8), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    incq %rcx
    jmp .L4_inner
.L4_row_end:
    mulsd %xmm8, %xmm0
    movq %rax, %rbx
    movsd (%r10,%rbx,8), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r10,%rbx,8)
    incq %rax
    jmp .L4_row

.done:
    vzeroupper
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size gemver, .-gemver
