    .text
    .globl heat3d
    .type heat3d, @function

# void heat3d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

heat3d:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $80, %rsp

    # Save arguments
    movq %rdi, -40(%rbp)    # tsteps
    movq %rsi, -48(%rbp)    # n
    movq %rdx, -56(%rbp)    # A
    movq %rcx, -64(%rbp)    # B

    # Compute n-2 (number of interior points per dimension)
    movq %rsi, %rax
    subq $2, %rax
    movq %rax, -8(%rbp)     # inner = n-2

    # Compute n2 = n*n and n3 = n*n*n (we only need n2)
    movq -48(%rbp), %rax    # n
    imulq %rax, %rax        # n*n
    movq %rax, -16(%rbp)    # n2 = n*n

    # Main loop over tsteps
    movq -40(%rbp), %r15    # tstep counter
    xorl %r14d, %r14d       # tstep index = 0

.Ltstep_loop:
    cmpq %r15, %r14
    jge .Ldone

    # --- First half: A -> B ---
    # for i = 1 to n-2
    movq $1, %r12           # i
.Li_loop_AB:
    cmpq -8(%rbp), %r12
    jg .Ldone_AB

    # for j = 1 to n-2
    movq $1, %r13           # j
.Lj_loop_AB:
    cmpq -8(%rbp), %r13
    jg .Ldone_j_AB

    # Compute base index: (i*n + j)*n + 1
    movq -48(%rbp), %rax    # n
    imulq %r12, %rax        # i*n
    addq %r13, %rax         # i*n + j
    imulq -48(%rbp), %rax   # (i*n+j)*n
    addq $1, %rax           # +1 for k=1
    movq %rax, %r11         # r11 = linear index for (i,j,1)

    # For each k from 1 to n-2
    movq $1, %r9            # k counter
.Lk_loop_AB:
    cmpq -8(%rbp), %r9
    jg .Ldone_k_AB

    # Compute idx = r11 + (k-1)
    movq %r11, %rax
    addq %r9, %rax
    subq $1, %rax           # rax = idx = (i*n+j)*n + k

    # Load A[idx] and neighbors
    movq -56(%rbp), %rcx    # A base
    movq %rax, %rbx
    shlq $3, %rbx           # byte offset = idx*8

    # Scalar loads
    movq %rbx, %rsi
    subq $8, %rsi
    movsd (%rcx,%rsi), %xmm0    # left (idx-1)

    movsd (%rcx,%rbx), %xmm1    # center (idx)
    movsd %xmm1, -72(%rbp)      # save center

    movq %rbx, %rsi
    addq $8, %rsi
    movsd (%rcx,%rsi), %xmm2    # right (idx+1)

    # y-direction: idx-n and idx+n
    movq -48(%rbp), %rax    # n
    movq %rax, %rdx
    shlq $3, %rdx           # n*8
    movq %rbx, %rsi
    subq %rdx, %rsi
    movsd (%rcx,%rsi), %xmm3    # up (idx-n)
    movq %rbx, %rsi
    addq %rdx, %rsi
    movsd (%rcx,%rsi), %xmm4    # down (idx+n)

    # z-direction: idx-n2 and idx+n2
    movq -16(%rbp), %rax    # n2
    shlq $3, %rax           # n2*8
    movq %rbx, %rsi
    subq %rax, %rsi
    movsd (%rcx,%rsi), %xmm5    # front (idx-n2)
    movq %rbx, %rsi
    addq %rax, %rsi
    movsd (%rcx,%rsi), %xmm6    # back (idx+n2)

    # Compute result: B[idx] = A[idx] + 0.125*(sum - 6*center)
    movsd .LC0(%rip), %xmm7    # 0.125

    # sum = left + right
    addsd %xmm0, %xmm2
    # sum += up
    addsd %xmm3, %xmm2
    # sum += down
    addsd %xmm4, %xmm2
    # sum += front
    addsd %xmm5, %xmm2
    # sum += back
    addsd %xmm6, %xmm2
    # sum = sum - 6*center
    movsd -72(%rbp), %xmm1   # center
    movsd %xmm1, %xmm0
    mulsd .LC1(%rip), %xmm0    # 6*center
    subsd %xmm0, %xmm2        # sum - 6*center
    # multiply by 0.125
    mulsd %xmm7, %xmm2
    # add center
    addsd %xmm1, %xmm2        # result

    # Store to B[idx]
    movq -64(%rbp), %rcx    # B base
    movsd %xmm2, (%rcx,%rbx)

    incq %r9                # k++
    jmp .Lk_loop_AB

.Ldone_k_AB:
    incq %r13               # j++
    addq -48(%rbp), %r11    # move r11 by n (since (i*n+j)*n changes by n when j++)
    jmp .Lj_loop_AB

.Ldone_j_AB:
    incq %r12               # i++
    jmp .Li_loop_AB

.Ldone_AB:
    # --- Second half: B -> A ---
    # Same logic, but source is B and destination is A
    movq $1, %r12           # i
.Li_loop_BA:
    cmpq -8(%rbp), %r12
    jg .Ldone_BA

    movq $1, %r13           # j
.Lj_loop_BA:
    cmpq -8(%rbp), %r13
    jg .Ldone_j_BA

    # Compute base index
    movq -48(%rbp), %rax
    imulq %r12, %rax
    addq %r13, %rax
    imulq -48(%rbp), %rax
    addq $1, %rax
    movq %rax, %r11

    movq $1, %r9
.Lk_loop_BA:
    cmpq -8(%rbp), %r9
    jg .Ldone_k_BA

    movq %r11, %rax
    addq %r9, %rax
    subq $1, %rax
    movq %rax, %rbx
    shlq $3, %rbx

    # Use B as source
    movq -64(%rbp), %rcx    # B base for reads

    movq %rbx, %rsi
    subq $8, %rsi
    movsd (%rcx,%rsi), %xmm0    # left

    movsd (%rcx,%rbx), %xmm1    # center
    movsd %xmm1, -72(%rbp)

    movq %rbx, %rsi
    addq $8, %rsi
    movsd (%rcx,%rsi), %xmm2    # right

    # y-direction
    movq -48(%rbp), %rax
    movq %rax, %rdx
    shlq $3, %rdx
    movq %rbx, %rsi
    subq %rdx, %rsi
    movsd (%rcx,%rsi), %xmm3    # up
    movq %rbx, %rsi
    addq %rdx, %rsi
    movsd (%rcx,%rsi), %xmm4    # down

    # z-direction
    movq -16(%rbp), %rax
    shlq $3, %rax
    movq %rbx, %rsi
    subq %rax, %rsi
    movsd (%rcx,%rsi), %xmm5    # front
    movq %rbx, %rsi
    addq %rax, %rsi
    movsd (%rcx,%rsi), %xmm6    # back

    movsd .LC0(%rip), %xmm7    # 0.125

    addsd %xmm0, %xmm2
    addsd %xmm3, %xmm2
    addsd %xmm4, %xmm2
    addsd %xmm5, %xmm2
    addsd %xmm6, %xmm2
    movsd -72(%rbp), %xmm1
    movsd %xmm1, %xmm0
    mulsd .LC1(%rip), %xmm0
    subsd %xmm0, %xmm2
    mulsd %xmm7, %xmm2
    addsd %xmm1, %xmm2

    # Store to A
    movq -56(%rbp), %rcx    # A base for writes
    movsd %xmm2, (%rcx,%rbx)

    incq %r9
    jmp .Lk_loop_BA

.Ldone_k_BA:
    incq %r13
    addq -48(%rbp), %r11
    jmp .Lj_loop_BA

.Ldone_j_BA:
    incq %r12
    jmp .Li_loop_BA

.Ldone_BA:
    incq %r14               # tstep index++
    jmp .Ltstep_loop

.Ldone:
    addq $80, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .section .rodata
.LC0:
    .double 0.125
.LC1:
    .double 6.0
    .size heat3d, .-heat3d
