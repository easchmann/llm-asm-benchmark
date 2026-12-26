.text
.globl gemver
.type gemver, @function

# void gemver(long n, double alpha, double beta, double *A, const double *u1,
#             const double *v1, const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# System V x86-64 calling convention:
# %rdi = n
# %rsi = alpha
# %rdx = beta
# %rcx = A
# %r8  = u1
# %r9  = v1
# stack: u2, v2, w, x, y, z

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

    # Stack layout at this point:
    # rbp
    # rbp+8  = saved rbx
    # rbp+16 = saved r12
    # rbp+24 = saved r13
    # rbp+32 = saved r14
    # rbp+40 = saved r15
    # rbp+48 = saved r11
    # rbp+56 = saved r10
    # rbp+64 = saved rcx
    # rbp+72 = u2
    # rbp+80 = v2
    # rbp+88 = w
    # rbp+96 = x
    # rbp+104 = y
    # rbp+112 = z

    # Save XMM6, XMM7 (callee-saved)
    movaps %xmm6, 120(%rbp)
    movaps %xmm7, 128(%rbp)

    # Save n
    mov %rdi, %r15

    # Save pointers
    mov %rcx, %r12    # A
    mov %r8,  %r13    # u1
    mov %r9,  %r14    # v1

    # Load from stack
    mov 72(%rbp), %r11    # u2
    mov 80(%rbp), %r10    # v2
    mov 88(%rbp), %rbx    # w
    mov 96(%rbp), %r9     # x
    mov 104(%rbp), %r8    # y
    mov 112(%rbp), %rcx   # z

    # Load alpha and beta
    # alpha is at the address in rsi
    movsd (%rsi), %xmm0
    # beta is at the address in rdx
    movsd (%rdx), %xmm1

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
    mulsd %xmm4, %xmm2
    mulsd %xmm5, %xmm3
    addsd %xmm3, %xmm2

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
    # Load beta into xmm1 (already in xmm1)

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
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2

    inc %rdx
    jmp .Lstep2_j

.Lstep2_next_i:
    # x[i] += beta * sum + z[i]
    mulsd %xmm1, %xmm2   # beta * sum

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
    # Load alpha into xmm0 (already in xmm0)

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
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2

    inc %rdx
    jmp .Lstep3_j

.Lstep3_next_i:
    # w[i] += alpha * sum
    mulsd %xmm0, %xmm2   # alpha * sum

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
    movaps 120(%rbp), %xmm6
    movaps 128(%rbp), %xmm7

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
