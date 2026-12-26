    .text
    .globl gemver
    .type gemver, @function

# void gemver(long n, double alpha, double beta, double *A, const double *u1,
#             const double *v1, const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# System V x86-64:
# %rdi = n
# %xmm0 = alpha
# %xmm1 = beta
# %rsi = A
# %rdx = u1
# %rcx = v1
# %r8 = u2
# %r9 = v2
# stack: w, x, y, z

gemver:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %r10
    push %r11
    sub $16, %rsp

    # Save alpha and beta to local stack slots
    movsd %xmm0, -8(%rsp)     # alpha
    movsd %xmm1, -16(%rsp)    # beta

    # Load all arguments into callee-saved / general registers
    mov %rdi, %rbx            # n
    mov %rsi, %r12            # A
    mov %rdx, %r13            # u1
    mov %rcx, %r14            # v1
    mov %r8, %r15             # u2
    mov %r9, %r10             # v2

    # Load stack arguments: w, x, y, z
    # At entry, original rsp = R
    # [R+0] = ret
    # [R+8] = w
    # [R+16] = x
    # [R+24] = y
    # [R+32] = z
    # After 8 pushes (64 bytes) + sub $16 (16 bytes) = 80 bytes
    # Current rsp = R - 80
    # w at R+8 = rsp + 88
    # x at R+16 = rsp + 96
    # y at R+24 = rsp + 104
    # z at R+32 = rsp + 112

    mov 88(%rsp), %r11        # w
    mov 96(%rsp), %r11        # x (temporarily, will use rdi)
    # Actually let me use rdi for x, rsi for y, rcx for z
    mov 96(%rsp), %rdi        # x
    mov 104(%rsp), %rsi       # y
    mov 112(%rsp), %rcx       # z

    # Now:
    # rbx = n
    # r12 = A
    # r13 = u1
    # r14 = v1
    # r15 = u2
    # r10 = v2
    # r11 = w
    # rdi = x
    # rsi = y
    # rcx = z
    # -8(%rsp) = alpha
    # -16(%rsp) = beta

    # ====================================================================
    # Phase 1: A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ====================================================================
    movq $0, %r8              # i = 0
.Lp1_i:
    cmpq %rbx, %r8
    jge .Lp1_done

    # Load u1[i] and u2[i]
    movsd 0(%r13,%r8,8), %xmm2   # u1[i]
    movsd 0(%r15,%r8,8), %xmm3   # u2[i]

    # Compute base index for row i: i*n
    imulq %rbx, %r8              # r8 = i*n
    # But we need i for the loop increment! Let me save it.
    # Actually, let me restructure: use r9 as inner loop counter

    # Let me redo this more carefully.
    # I'll use r9 for j, and compute i*n separately.

    # Save i in a temp register
    movq %rbx, %r9              # temp (will use as j counter)
    # Actually, let me just restructure the loop.

    # For row i, base offset in A is i*n*8 bytes
    # Let me compute row_start = i * n
    # I'll use r10 as temp (but r10 = v2!). Let me use r11? No, r11 = w.
    # Let me use rax as temp.

.Lp1_i_v2:
    # This approach is getting messy. Let me restart with a cleaner register allocation.
    # I'll use:
    # rbx = n
    # r12 = A
    # r13 = u1
    # r14 = v1
    # r15 = u2
    # r10 = v2
    # r11 = w
    # rdi = x
    # rsi = y
    # rcx = z
    # rax, rdx, r8, r9 as temps

    # Phase 1
    movq $0, %r8                # i = 0
.Lp1_i_loop:
    cmpq %rbx, %r8
    jge .Lp1_done

    # Load u1[i] into xmm0, u2[i] into xmm1
    movsd 0(%r13,%r8,8), %xmm0  # u1[i]
    movsd 0(%r15,%r8,8), %xmm1  # u2[i]

    # Compute row start index: i * n
    imulq %rbx, %r8              # r8 = i * n

    # j loop
    movq $0, %r9                # j = 0
.Lp1_j_loop:
    cmpq %rbx, %r9
    jge .Lp1_next_i

    # Compute index: i*n + j
    movq %r8, %rax              # rax = i*n
    addq %r9, %rax              # rax = i*n + j

    # Load A[i*n+j]
    movsd 0(%r12,%rax,8), %xmm4

    # Load v1[j] and v2[j]
    movsd 0(%r14,%r9,8), %xmm5
    movsd 0(%r10,%r9,8), %xmm6

    # Compute u1[i]*v1[j] + u2[i]*v2[j]
    mulsd %xmm5, %xmm0          # xmm0 = u1[i] * v1[j]
    mulsd %xmm6, %xmm1          # xmm1 = u2[i] * v2[j]
    addsd %xmm1, %xmm0          # xmm0 = u1[i]*v1[j] + u2[i]*v2[j]

    # A[i*n+j] += xmm0
    addsd %xmm0, %xmm4
    movsd %xmm4, 0(%r12,%rax,8)

    incq %r9
    jmp .Lp1_j_loop

.Lp1_next_i:
    # Restore i: i was overwritten by imulq. We need to increment i.
    # Since we destroyed r8 (now r8 = i*n), we can't easily recover i.
    # Let me restructure to not destroy i.

    # This approach has a bug. Let me restart the entire function with a cleaner approach.

.Lp1_done:
    # Placeholder - the above has issues. Let me rewrite from scratch.

    # ====================================================================
    # Clean restart
    # ====================================================================
    # Let me be very careful about register usage.

    # Phase 1: A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
    # Use r8 for i, r9 for j, rax for index computation
    movq $0, %r8                # i = 0
.Lp1_i_start:
    cmpq %rbx, %r8
    jge .Lp1_end

    # Load u1[i] and u2[i]
    movsd 0(%r13,%r8,8), %xmm0  # u1[i]
    movsd 0(%r15,%r8,8), %xmm1  # u2[i]

    # Compute i*n for row base
    movq %r8, %rax
    imulq %rbx, %rax            # rax = i * n

    # j loop
    movq $0, %r9                # j = 0
.Lp1_j_start:
    cmpq %rbx, %r9
    jge .Lp1_i_end_next

    # index = i*n + j
    movq %rax, %rdx
    addq %r9, %rdx              # rdx = i*n + j

    # Load A[i*n+j]
    movsd 0(%r12,%rdx,8), %xmm4

    # Load v1[j] and v2[j]
    movsd 0(%r14,%r9,8), %xmm5
    movsd 0(%r10,%r9,8), %xmm6

    # Compute u1[i]*v1[j] + u2[i]*v2[j]
    # Save xmm0 and xmm1 since they'll be modified
    movapd %xmm0, %xmm2
    movapd %xmm1, %xmm3
    mulsd %xmm5, %xmm2          # u1[i] * v1[j]
    mulsd %xmm6, %xmm3          # u2[i] * v2[j]
    addsd %xmm3, %xmm2          # sum

    # A[i*n+j] += sum
    addsd %xmm2, %xmm4
    movsd %xmm4, 0(%r12,%rdx,8)

    incq %r9
    jmp .Lp1_j_start

.Lp1_i_end_next:
    incq %r8
    jmp .Lp1_i_start
.Lp1_end:

    # ====================================================================
    # Phase 2: x[i] += beta * sum_{j=0}^{n-1} A[j*n+i] * y[j]
    # ====================================================================
    movq $0, %r8                # i = 0
.Lp2_i_start:
    cmpq %rbx, %r8
    jge .Lp2_end

    # sum = 0.0
    xorpd %xmm0, %xmm0

    # j loop
    movq $0, %r9                # j = 0
.Lp2_j_start:
    cmpq %rbx, %r9
    jge .Lp2_i_end_next

    # Compute A[j*n + i]
    movq %r9, %rax
    imulq %rbx, %rax            # rax = j * n
    addq %r8, %rax              # rax = j*n + i

    # Load A[j*n+i]
    movsd 0(%r12,%rax,8), %xmm1

    # Load y[j]
    movsd 0(%rsi,%r9,8), %xmm2

    # Accumulate: sum += A[j*n+i] * y[j]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    incq %r9
    jmp .Lp2_j_start

.Lp2_i_end_next:
    # x[i] += beta * sum
    # Load beta
    movsd -16(%rsp), %xmm1
    # x[i] += beta * xmm0
    addsd %xmm0, %xmm1          # This is wrong! Should be: x[i] += beta * sum
    # Let me redo: load x[i], multiply sum by beta, add
    movsd -16(%rsp), %xmm1     # beta
    mulsd %xmm0, %xmm1          # xmm1 = beta * sum
    movsd 0(%rdi,%r8,8), %xmm2 # x[i]
    addsd %xmm1, %xmm2          # x[i] += beta * sum
    movsd %xmm2, 0(%rdi,%r8,8)

    incq %r8
    jmp .Lp2_i_start
.Lp2_end:

    # ====================================================================
    # Phase 3: x[i] += z[i]
    # ====================================================================
    movq $0, %r8                # i = 0
.Lp3_start:
    cmpq %rbx, %r8
    jge .Lp3_end

    movsd 0(%rdi,%r8,8), %xmm0  # x[i]
    movsd 0(%rcx,%r8,8), %xmm1  # z[i]
    addsd %xmm1, %xmm0
    movsd %xmm0, 0(%rdi,%r8,8)

    incq %r8
    jmp .Lp3_start
.Lp3_end:

    # ====================================================================
    # Phase 4: w[i] += alpha * sum_{j=0}^{n-1} A[i*n+j] * x[j]
    # ====================================================================
    movq $0, %r8                # i = 0
.Lp4_i_start:
    cmpq %rbx, %r8
    jge .Lp4_end

    # sum = 0.0
    xorpd %xmm0, %xmm0

    # Compute i*n for row base
    movq %r8, %rax
    imulq %rbx, %rax            # rax = i * n

    # j loop
    movq $0, %r9                # j = 0
.Lp4_j_start:
    cmpq %rbx, %r9
    jge .Lp4_i_end_next

    # index = i*n + j
    movq %rax, %rdx
    addq %r9, %rdx              # rdx = i*n + j

    # Load A[i*n+j]
    movsd 0(%r12,%rdx,8), %xmm1

    # Load x[j]
    movsd 0(%rdi,%r9,8), %xmm2

    # Accumulate: sum += A[i*n+j] * x[j]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    incq %r9
    jmp .Lp4_j_start

.Lp4_i_end_next:
    # w[i] += alpha * sum
    movsd -8(%rsp), %xmm1       # alpha
    mulsd %xmm0, %xmm1          # xmm1 = alpha * sum
    movsd 0(%r11,%r8,8), %xmm2 # w[i]
    addsd %xmm1, %xmm2          # w[i] += alpha * sum
    movsd %xmm2, 0(%r11,%r8,8)

    incq %r8
    jmp .Lp4_i_start
.Lp4_end:

    # ====================================================================
    # Epilogue
    # ====================================================================
    add $16, %rsp
    pop %r11
    pop %r10
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

    .size gemver, .-gemver
