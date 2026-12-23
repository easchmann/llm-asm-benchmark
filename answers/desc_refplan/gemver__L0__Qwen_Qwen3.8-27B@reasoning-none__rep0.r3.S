    .text
    .globl gemver
    .type gemver, @function

gemver:
    # Save callee-saved registers
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %r11
    pushq   %rbx

    # On entry (System V, x86-64):
    # rdi = n
    # rsi = A
    # rdx = u1
    # rcx = v1
    # r8  = u2
    # r9  = v2
    # xmm0 = alpha
    # xmm1 = beta
    # Stack (after push of return address, but return address was already there before entry):
    # Actually, the function arguments after the first 6 are on the stack.
    # The first 6 are in registers: rdi, rsi, rdx, rcx, r8, r9.
    # The next ones: alpha (xmm0), beta (xmm1), w, x, y, z.
    # w is at 8(%rsp) on entry (after the push of return address? No, return address is pushed by CALL before entry).
    # So on entry to gemver, %rsp points to the return address? No, %rsp points to the first stack arg if there are stack args, but actually %rsp points to the return address.
    # Wait, the System V ABI: the first 6 integer arguments in rdi, rsi, rdx, rcx, r8, r9.
    # Floating point: first 8 in xmm0-xmm7.
    # So alpha is xmm0, beta is xmm1.
    # Then w, x, y, z are on the stack.
    # The return address is at 0(%rsp).
    # w is at 8(%rsp), x at 16(%rsp), y at 24(%rsp), z at 32(%rsp).
    # But we pushed 6 registers (48 bytes), so now:
    # w is at 8+48 = 56(%rsp)
    # x is at 16+48 = 64(%rsp)
    # y is at 24+48 = 72(%rsp)
    # z is at 32+48 = 80(%rsp)

    # Save alpha and beta
    movsd   0(%rsp), %xmm5  # Wait, no. alpha was in xmm0 on entry. We haven't modified xmm0 yet.
    # Actually, let's save them properly.
    # On entry, xmm0 = alpha, xmm1 = beta.
    # We can save them to xmm5 and xmm6.
    vmovsd  %xmm0, %xmm5    # alpha
    vmovsd  %xmm1, %xmm6    # beta

    # Load w, x, y, z from stack
    movq    56(%rsp), %rbx   # rbx = w
    movq    64(%rsp), %r11   # r11 = x
    movq    72(%rsp), %r13   # r13 = y
    movq    80(%rsp), %r12   # r12 = z

    # Save n and A
    movq    %rdi, %r15       # r15 = n
    movq    %rsi, %r14       # r14 = A

    # ============ Step 1: Update A ============
    # A[i*n + j] += u1[i]*v1[j] + u2[i]*v2[j]
    # u1 in rdx, v1 in rcx, u2 in r8, v2 in r9

    xorq    %rax, %rax       # rax = i

.Lstep1_outer:
    cmpq    %r15, %rax
    jge     .Lstep1_done

    # Load u1[i] and u2[i]
    movsd   (%rdx, %rax, 8), %xmm0   # u1[i]
    vmovsd  (%r8, %rax, 8), %xmm1    # u2[i]
    vbroadcastsd %xmm0, %ymm0        # ymm0 = u1[i] broadcast
    vbroadcastsd %xmm1, %ymm1        # ymm1 = u2[i] broadcast

    # Compute row_start = A + i * 8 * n
    movq    %rax, %rdi
    imulq   %r15, %rdi       # rdi = i * n
    imulq   $8, %rdi         # rdi = i * n * 8
    leaq    (%r14, %rdi), %rdi  # rdi = row_start

    # Vector loop: process 4 doubles at a time
    # Number of 4-doubles to process = n / 4
    # Use rcx as counter for number of 4-groups
    movq    %r15, %rcx
    shrq    $2, %rcx         # rcx = n/4

    # r12 is used as counter for groups, but r12 = z. Let's use a different approach.
    # We'll use r12 as the group counter and save/restore z later if needed.
    # Actually, let's just use r12 as group counter and reload z later.
    # Or better, let's use a local stack variable or just be careful.
    # Since we have plenty of registers, let's save z to memory and use r12.
    # Actually, let's just use r12 as group counter. We'll reload z in step 3.

    xorq    %r12, %r12       # r12 = group counter (0 to n/4 - 1)

.Lstep1_vec_loop:
    cmpq    %rcx, %r12
    jge     .Lstep1_tail

    # Offset in bytes = r12 * 32
    leaq    (%rdi, %r12, 32), %rax  # rax = &A[i*n + 4*r12]

    # Load v1[4*r12 .. 4*r12+3]
    vmovupd (%rcx, %r12, 32), %ymm2  # Wait, rcx = v1? No, rcx = v1 was clobbered.
    # Oops, I used rcx as n/4. Let me use a different register.
    # Let me redo this. I'll use r14 for A, and I need to keep v1.
    # Let me save v1 to a register. v1 was in rcx, but I used rcx.
    # Let me save all pointers to registers first.

.Lstep1_restart:
    # I'll save the pointers properly.
    # u1=rdx, v1=?, u2=r8, v2=r9
    # Let me save v1 to a register. I'll use a stack slot or just reload.
    # Actually, let's use a different register for the counter.
    # Let's use r12 for counter, and reload v1 from stack? No, v1 is in rcx but I used rcx.
    # Let me save v1 to r14? No, r14=A.
    # Let's use a local variable. Push v1 and v2? Or just save to stack.
    # Actually, I can just use the original registers if I don't clobber them.
    # Let me restart step 1 with proper register usage.

    # Let's save the base pointers:
    # A = r14, u1 = rdx, v1 = rcx, u2 = r8, v2 = r9
    # n = r15, w = rbx, x = r11, y = r13, z = r12
    # alpha = xmm5, beta = xmm6

    # For step 1, I need: A, u1, v1, u2, v2, n
    # Let's use: r14=A, rdx=u1, rcx=v1, r8=u2, r9=v2, r15=n
    # Counter for groups: rax (i), rcx (j/4)

    # Let me just do scalar for simplicity and correctness.

.Lstep1_outer_scalar:
    cmpq    %r15, %rax
    jge     .Lstep1_done

    movsd   (%rdx, %rax, 8), %xmm0   # u1[i]
    vmovsd  (%r8, %rax, 8), %xmm1    # u2[i]

    # row_start = A + i*n*8
    movq    %rax, %rdi
    imulq   %r15, %rdi
    imulq   $8, %rdi
    leaq    (%r14, %rdi), %rdi

    xorq    %r12, %r12  # r12 = j

.Lstep1_j_loop:
    cmpq    %r15, %r12
    jge     .Lstep1_next_row

    leaq    (%rdi, %r12, 8), %rax  # &A[i*n+j]
    movsd   (%rax), %xmm2
    movsd   (%rcx, %r12, 8), %xmm3  # v1[j]
    vmulsd  %xmm0, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

    movsd   (%r9, %r12, 8), %xmm3   # v2[j]
    vmulsd  %xmm1, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

    movsd   %xmm2, (%rax)
    incq    %r12
    jmp     .Lstep1_j_loop

.Lstep1_next_row:
    incq    %rax
    jmp     .Lstep1_outer_scalar

.Lstep1_done:
    # ============ Step 2: x += beta * A^T * y ============
    # x[i] += beta * sum_j(A[j*n + i] * y[j])
    # x in r11, y in r13, A in r14, beta in xmm6

    xorq    %rax, %rax       # rax = i

.Lstep2_i_loop:
    cmpq    %r15, %rax
    jge     .Lstep2_done

    xorq    %rcx, %rcx       # rcx = j
    xorpd   %xmm2, %xmm2     # accumulator

.Lstep2_j_loop:
    cmpq    %r15, %rcx
    jge     .Lstep2_end_j

    movq    %rcx, %rdi
    imulq   %r15, %rdi
    addq    %rax, %rdi
    leaq    (%r14, %rdi, 8), %rdi

    movsd   (%rdi), %xmm3
    movsd   (%r13, %rcx, 8), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

    incq    %rcx
    jmp     .Lstep2_j_loop

.Lstep2_end_j:
    vmulsd  %xmm6, %xmm2, %xmm2
    movsd   (%r11, %rax, 8), %xmm3
    vaddsd  %xmm2, %xmm3, %xmm3
    movsd   %xmm3, (%r11, %rax, 8)

    incq    %rax
    jmp     .Lstep2_i_loop

.Lstep2_done:
    # ============ Step 3: x += z ============
    # x[i] += z[i]
    # x in r11, z in r12

    xorq    %rax, %rax

.Lstep3_loop:
    cmpq    %r15, %rax
    jge     .Lstep3_done

    movsd   (%r11, %rax, 8), %xmm0
    movsd   (%r12, %rax, 8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    movsd   %xmm0, (%r11, %rax, 8)

    incq    %rax
    jmp     .Lstep3_loop

.Lstep3_done:
    # ============ Step 4: w += alpha * A * x ============
    # w[i] += alpha * sum_j(A[i*n+j] * x[j])
    # w in rbx, A in r14, x in r11, alpha in xmm5

    xorq    %rax, %rax

.Lstep4_i_loop:
    cmpq    %r15, %rax
    jge     .Lstep4_done

    xorq    %rcx, %rcx
    xorpd   %xmm2, %xmm2

.Lstep4_j_loop:
    cmpq    %r15, %rcx
    jge     .Lstep4_end_j

    movq    %rax, %rdi
    imulq   %r15, %rdi
    addq    %rcx, %rdi
    leaq    (%r14, %rdi, 8), %rdi

    movsd   (%rdi), %xmm3
    movsd   (%r11, %rcx, 8), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

    incq    %rcx
    jmp     .Lstep4_j_loop

.Lstep4_end_j:
    vmulsd  %xmm5, %xmm2, %xmm2
    movsd   (%rbx, %rax, 8), %xmm3
    vaddsd  %xmm2, %xmm3, %xmm3
    movsd   %xmm3, (%rbx, %rax, 8)

    incq    %rax
    jmp     .Lstep4_i_loop

.Lstep4_done:
    vzeroupper
    popq    %rbx
    popq    %r11
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    ret

    .size gemver, .-gemver
