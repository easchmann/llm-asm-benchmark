.text
.globl gemver
.type gemver, @function

# void gemver(long n, double alpha, double beta, double *A, const double *u1,
#             const double *v1, const double *v1, const double *v2,
#             double *w, double *x, const double *y, const double *z)

gemver:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %r11
    push %r10
    push %rcx

    sub $8, %rsp

    # Save XMM6, XMM7 (callee-saved)
    movaps %xmm6, 72(%rbp)
    movaps %xmm7, 80(%rbp)

    # System V calling convention:
    # %rdi = n
    # %rsi = alpha
    # %rdx = beta
    # %rcx = A
    # %r8  = u1
    # %r9  = v1
    # stack: u2, v2, w, x, y, z (at rbp+16, rbp+24, rbp+32, rbp+40, rbp+48, rbp+56)

    # Save n
    mov %rdi, %r15

    # Save pointers
    mov %rcx, %r12    # A
    mov %r8,  %r13    # u1
    mov %r9,  %r14    # v1

    # Load from stack (after push rbp and our pushes)
    # After push %rbp, rsp points to saved rbp
    # Our pushes: rbx, r12, r13, r14, r15, r11, r10, rcx
    # Then sub $8, %rsp
    # So rbp points to saved rbp
    # rbp+8  = saved rbx
    # rbp+16 = saved r12
    # rbp+24 = saved r13
    # rbp+32 = saved r14
    # rbp+40 = saved r15
    # rbp+48 = saved r11
    # rbp+56 = saved r10
    # rbp+64 = saved rcx
    # rbp+72 = xmm6 save
    # rbp+80 = xmm7 save
    # The original stack args are at higher addresses
    # Before push %rbp, rsp was at the first stack arg (u2)
    # After push %rbp, saved rbp is at rbp, and original rsp (now rbp+8) has u2
    # Wait, let me reconsider. At function entry:
    # rsp points to u2 (first stack arg)
    # We push rbp, so saved rbp goes to old rsp, new rsp = old rsp - 8
    # rbp = new rsp = old rsp - 8
    # So old rsp = rbp + 8
    # u2 is at old rsp = rbp + 8
    # v2 is at old rsp + 8 = rbp + 16
    # w is at old rsp + 16 = rbp + 24
    # x is at old rsp + 24 = rbp + 32
    # y is at old rsp + 32 = rbp + 40
    # z is at old rsp + 40 = rbp + 48
    # But we also pushed other registers after push rbp!
    # Let me redo this. At entry: rsp points to u2.
    # push %rbp: [rsp-8] = old rbp, rsp -= 8. Now rbp = rsp.
    # push %rbx: [rsp-8] = rbx, rsp -= 8
    # push %r12: [rsp-8] = r12, rsp -= 8
    # push %r13: [rsp-8] = r13, rsp -= 8
    # push %r14: [rsp-8] = r14, rsp -= 8
    # push %r15: [rsp-8] = r15, rsp -= 8
    # push %r11: [rsp-8] = r11, rsp -= 8
    # push %r10: [rsp-8] = r10, rsp -= 8
    # push %rcx: [rsp-8] = rcx, rsp -= 8
    # sub $8, %rsp
    # Total offset from original rsp: 8 (rbp) + 8*7 (other pushes) + 8 = 8+56+8 = 72
    # rbp = original_rsp - 8
    # original_rsp = rbp + 8
    # u2 is at original_rsp = rbp + 8
    # v2 is at original_rsp + 8 = rbp + 16
    # w is at original_rsp + 16 = rbp + 24
    # x is at original_rsp + 24 = rbp + 32
    # y is at original_rsp + 32 = rbp + 40
    # z is at original_rsp + 40 = rbp + 48

    mov (rbp+8),  %r11   # u2
    mov (rbp+16), %r10   # v2
    mov (rbp+24), %rbx   # w
    mov (rbp+32), %r14   # x  -- wait, r14 already has v1. Let me use a different register.

    # Let me reorganize. I need: A, u1, v1, u2, v2, w, x, y, z, n, alpha, beta
    # A = r12, u1 = r13, v1 = need a register, u2 = r11, v2 = r10, w = rbx, x = ?, y = ?, z = ?
    # Let me use r14 for x, and store v1 somewhere else or reload.
    # Actually, let me just load all pointers into registers.

    # Let me restart register allocation:
    # r15 = n
    # r12 = A
    # r13 = u1
    # r11 = v1
    # r10 = u2
    # r9  = v2  -- but r9 was used for v1. Let me reload.
    # Let me be more careful.

    # I'll store all pointers in memory first, then load as needed.
    # Actually, let me just use a clean approach.

    # Reload: Let me put pointers in registers carefully.
    # n -> r15
    # A -> r12
    # u1 -> r13
    # v1 -> r14
    # u2 -> r11
    # v2 -> r10
    # w  -> rbx
    # x  -> r14 -- conflict with v1!
    # Let me use: v1 -> r11, u2 -> r10, v2 -> r13 -- no, r13 is u1.
    # 
    # Let me use these:
    # r15 = n
    # r12 = A
    # r13 = u1
    # r14 = v1
    # r11 = u2
    # r10 = v2
    # rbx = w
    # r13 is u1, so x needs a different reg. Let me load x, y, z from stack when needed,
    # or use another strategy. Since we have many pointers, let me just load them
    # from the stack frame each time we need them, or store them in local variables.

    # Let me use local stack variables for pointers to keep things clean.
    # But that's slow. Let me just be careful with registers.

    # Available GPRs (after saves): rdi, rsi, rdx, r8, r9 (can clobber), 
    # and I've saved rbx, r12-r15, r10, r11, rcx.
    # Let me use:
    # r15 = n
    # r12 = A
    # r13 = u1
    # r14 = v1
    # r11 = u2
    # r10 = v2
    # rbx = w
    # r9  = x (will load from stack)
    # r8  = y (will load from stack)
    # rcx = z (will load from stack) -- but rcx was saved, I can reuse the saved location
    # Actually, I pushed rcx, so I can use rcx as a temp. Let me just load x, y, z from stack.

    # Load x, y, z pointers
    mov (rbp+32), %r9    # x
    mov (rbp+40), %r8    # y
    mov (rbp+48), %rcx   # z

    # Load alpha and beta
    mov %rsi, %rax
    movsd (%rax), %xmm0
    mov %rdx, %rax
    movsd (%rax), %xmm1

    # Save alpha and beta to xmm6 and xmm7
    movsd %xmm0, 72(%rbp)
    movsd %xmm1, 80(%rbp)

    # Check if n <= 0
    cmp $0, %r15
    jle .Ldone

    # ==========================================================
    # Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ==========================================================
    mov $0, %rdi    # i
.Lstep1_i:
    cmp %r15, %rdi
    jge .Lstep1_done

    # Load u1[i] and u2[i]
    lea (%r13, %rdi, 8), %rsi
    movsd (%rsi), %xmm2
    lea (%r11, %rdi, 8), %rsi
    movsd (%rsi), %xmm3

    # Compute row start: A + i*n
    mov %rdi, %rax
    imul %r15, %rax
    lea (%r12, %rax, 8), %rsi   # rsi = &A[i][0]

    mov $0, %rdx    # j
.Lstep1_j:
    cmp %r15, %rdx
    jge .Lstep1_next_i

    # Load v1[j] and v2[j]
    lea (%r14, %rdx, 8), %rax
    movsd (%rax), %xmm4
    lea (%r10, %rdx, 8), %rax
    movsd (%rax), %xmm5

    # temp = u1[i]*v1[j] + u2[i]*v2[j]
    mulpd %xmm4, %xmm2
    mulpd %xmm5, %xmm3
    addpd %xmm3, %xmm2

    # A[i][j] += temp
    lea (%rsi, %rdx, 8), %rax
    movsd (%rax), %xmm6
    addsd %xmm2, %xmm6
    movsd %xmm6, (%rax)

    inc %rdx
    jmp .Lstep1_j

.Lstep1_next_i:
    inc %rdi
    jmp .Lstep1_i

.Lstep1_done:
    # ==========================================================
    # Step 2: x[i] += beta * sum_j(A[j][i] * y[j]) + z[i]
    # ==========================================================
    # Load beta into xmm1
    movsd 80(%rbp), %xmm1

    mov $0, %rdi    # i
.Lstep2_i:
    cmp %r15, %rdi
    jge .Lstep2_done

    xorpd %xmm2, %xmm2   # sum = 0.0
    mov $0, %rdx    # j
.Lstep2_j:
    cmp %r15, %rdx
    jge .Lstep2_next_i

    # A[j][i] at A + (j*n + i)
    mov %rdx, %rax
    imul %r15, %rax
    add %rdi, %rax
    lea (%r12, %rax, 8), %rax
    movsd (%rax), %xmm3

    # y[j]
    lea (%r8, %rdx, 8), %rax
    movsd (%rax), %xmm4

    # sum += A[j][i] * y[j]
    mulpd %xmm4, %xmm3
    addpd %xmm3, %xmm2

    inc %rdx
    jmp .Lstep2_j

.Lstep2_next_i:
    # x[i] += beta * sum + z[i]
    mulpd %xmm1, %xmm2   # beta * sum

    # x[i]
    lea (%r9, %rdi, 8), %rax
    movsd (%rax), %xmm3
    addsd %xmm2, %xmm3

    # z[i]
    lea (%rcx, %rdi, 8), %rax
    movsd (%rax), %xmm4
    addsd %xmm4, %xmm3

    # Store back to x[i]
    lea (%r9, %rdi, 8), %rax
    movsd %xmm3, (%rax)

    inc %rdi
    jmp .Lstep2_i

.Lstep2_done:
    # ==========================================================
    # Step 3: w[i] += alpha * sum_j(A[i][j] * x[j])
    # ==========================================================
    # Load alpha into xmm0
    movsd 72(%rbp), %xmm0

    mov $0, %rdi    # i
.Lstep3_i:
    cmp %r15, %rdi
    jge .Lstep3_done

    xorpd %xmm2, %xmm2   # sum = 0.0
    mov $0, %rdx    # j
.Lstep3_j:
    cmp %r15, %rdx
    jge .Lstep3_next_i

    # A[i][j] at A + (i*n + j)
    mov %rdi, %rax
    imul %r15, %rax
    add %rdx, %rax
    lea (%r12, %rax, 8), %rax
    movsd (%rax), %xmm3

    # x[j]
    lea (%r9, %rdx, 8), %rax
    movsd (%rax), %xmm4

    # sum += A[i][j] * x[j]
    mulpd %xmm4, %xmm3
    addpd %xmm3, %xmm2

    inc %rdx
    jmp .Lstep3_j

.Lstep3_next_i:
    # w[i] += alpha * sum
    mulpd %xmm0, %xmm2   # alpha * sum

    # w[i]
    lea (%rbx, %rdi, 8), %rax
    movsd (%rax), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, (%rax)

    inc %rdi
    jmp .Lstep3_i

.Lstep3_done:
.Ldone:
    # Restore XMM6, XMM7
    movsd 72(%rbp), %xmm6
    movsd 80(%rbp), %xmm7

    add $8, %rsp
    pop %rcx
    pop %r10
    pop %r11
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.size gemver, .-gemver
