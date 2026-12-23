    .text
    .globl bicg
    .type bicg, @function
bicg:
    # Save callee-saved registers
    push %r12
    push %r13
    push %r14
    push %r15

    # Load r pointer from stack (offset: 4 pushes * 8 + 8 return addr = 40)
    mov 40(%rsp), %r15

    # Zero the output vector s (length m)
    xor %r13, %r13
.Lzero_s:
    cmp %r13, %rdi           # j < m ?
    jge .Lzero_s_done
    vxorpd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, (%rcx,%r13,8)
    inc %r13
    jmp .Lzero_s
.Lzero_s_done:

    # Main loop over rows i = 0..n-1
    xor %r12, %r12           # i = 0
.Lrow_loop:
    cmp %r12, %rsi           # i < n ?
    jge .Ldone

    # r14 = &A[i*m]
    mov %r12, %rax
    imul %rdi, %rax          # i*m
    lea (%rdx,%rax,8), %r14

    # Broadcast r[i] into ymm3
    movsd (%r15,%r12,8), %xmm0
    vbroadcastsd %xmm0, %ymm3

    # Initialize q accumulator (ymm0) to 0
    vxorpd %ymm0, %ymm0, %ymm0

    # Vector loop for j, if m >= 4
    cmp $4, %rdi
    jl .Lvector_done
    xor %r13, %r13           # j = 0
    mov %rdi, %rax
    sub $4, %rax             # limit = m-4

.Lvector_loop:
    # Load A[j..j+3] and p[j..j+3]
    vmovupd (%r14,%r13,8), %ymm1
    vmovupd (%r9,%r13,8), %ymm2

    # q_acc += A * p
    vmulpd %ymm1, %ymm2, %ymm4
    vaddpd %ymm0, %ymm4, %ymm0

    # s[j..j+3] += A * r[i]
    vmulpd %ymm1, %ymm3, %ymm5
    vmovupd (%rcx,%r13,8), %ymm6
    vaddpd %ymm5, %ymm6, %ymm6
    vmovupd %ymm6, (%rcx,%r13,8)

    add $4, %r13
    cmp %r13, %rax           # j <= limit ?
    jge .Lvector_loop

.Lvector_done:
    # Reduce ymm0 to scalar sum -> xmm4
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm0, %xmm1, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovapd %xmm0, %xmm4

    # Scalar tail for remaining j
.Lscalar_loop:
    cmp %r13, %rdi           # j < m ?
    jge .Lscalar_done

    # Load A[j] and p[j]
    movsd (%r14,%r13,8), %xmm5
    movsd (%r9,%r13,8), %xmm2

    # q += A[j] * p[j]
    movsd %xmm5, %xmm1
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm4

    # s[j] += A[j] * r[i]
    movsd %xmm5, %xmm6
    mulsd %xmm3, %xmm6       # xmm3 low bits contain r[i]
    movsd (%rcx,%r13,8), %xmm7
    addsd %xmm6, %xmm7
    movsd %xmm7, (%rcx,%r13,8)

    inc %r13
    jmp .Lscalar_loop

.Lscalar_done:
    # Store q[i]
    movsd %xmm4, (%r8,%r12,8)
    inc %r12
    jmp .Lrow_loop

.Ldone:
    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    ret
    .size bicg, .-bicg
