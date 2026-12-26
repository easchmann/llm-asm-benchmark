.text
.globl gemver
.type gemver, @function

# void gemver(long n, double alpha, double beta, double *A, const double *u1,
#             const double *v1, const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)

gemver:
    push %rbp
    mov %rsp, %rbp
    push %r15
    push %r14
    push %r13
    push %r12
    push %r11
    push %r10
    push %r9
    push %r8
    push %rcx
    push %rdx
    push %rsi
    push %rdi
    sub $16, %rsp
    
    # Save XMM6, XMM7 (callee-saved)
    movaps %xmm6, 88(%rbp)
    movaps %xmm7, 96(%rbp)
    
    # n is in rdi
    mov %rdi, %r12
    
    # Load A (rcx), u1 (r8), v1 (r9)
    mov %rcx, %r13
    mov %r8, %r14
    mov %r9, %r15
    
    # Load u2, v2, w, x, y, z from stack
    # Original [rsp+0x28]=u2, [rsp+0x30]=v2, [rsp+0x38]=w, [rsp+0x40]=x, [rsp+0x48]=y, [rsp+0x50]=z
    # rbp = old_rsp - 8, so old_rsp = rbp + 8
    # u2 at rbp+8+0x28 = rbp+0x30
    # v2 at rbp+8+0x30 = rbp+0x38
    # w  at rbp+8+0x38 = rbp+0x40
    # x  at rbp+8+0x40 = rbp+0x48
    # y  at rbp+8+0x48 = rbp+0x50
    # z  at rbp+8+0x50 = rbp+0x58
    mov 0x30(%rbp), %r11
    mov 0x38(%rbp), %r10
    mov 0x40(%rbp), %rbx
    mov 0x48(%rbp), %rax
    mov 0x50(%rbp), %rcx
    mov 0x58(%rbp), %r8
    
    # Load alpha (in rsi) and beta (in rdx)
    movq %rsi, %rax
    movsd (%rax), %xmm6
    movq %rdx, %rax
    movsd (%rax), %xmm7
    
    # Check n
    test %r12, %r12
    jle .Lepilogue
    
    # ==========================================================
    # Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ==========================================================
    mov $0, %rcx                    # rcx = i (row)
.Lstep1_i:
    cmp %r12, %rcx
    jge .Lstep1_done
    
    # Load u1[i], u2[i]
    lea (%r14, %rcx, 8), %rdx
    movsd (%rdx), %xmm0
    lea (%r11, %rcx, 8), %rdx
    movsd (%rdx), %xmm1
    
    # Compute row offset: i * n * 8
    mov %rcx, %rax
    imul %r12, %rax
    lea (%r13, %rax, 8), %rdx      # rdx = &A[i][0]
    
    mov $0, %rax                    # rax = j (col)
.Lstep1_j:
    cmp %r12, %rax
    jge .Lstep1_next_i
    
    # Load v1[j], v2[j]
    lea (%r15, %rax, 8), %r9
    movsd (%r9), %xmm2
    lea (%r10, %rax, 8), %r9
    movsd (%r9), %xmm3
    
    # temp = u1[i]*v1[j] + u2[i]*v2[j]
    mulpd %xmm2, %xmm0
    mulpd %xmm3, %xmm1
    addpd %xmm1, %xmm0
    
    # A[i][j] += temp
    lea (%rdx, %rax, 8), %r9
    movsd (%r9), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%r9)
    
    inc %rax
    jmp .Lstep1_j

.Lstep1_next_i:
    inc %rcx
    jmp .Lstep1_i

.Lstep1_done:
    # ==========================================================
    # Step 2: x[i] += beta * sum_j(A[j][i] * y[j]) + z[i]
    # ==========================================================
    mov $0, %rcx                    # rcx = i
.Lstep2_i:
    cmp %r12, %rcx
    jge .Lstep2_done
    
    # sum = 0.0
    xorpd %xmm0, %xmm0
    mov $0, %rax                    # rax = j
.Lstep2_j:
    cmp %r12, %rax
    jge .Lstep2_next_i
    
    # A[rax][rcx] is at A + (rax * n + rcx) * 8
    mov %rax, %r9
    imul %r12, %r9
    add %rcx, %r9
    lea (%r13, %r9, 8), %r9
    movsd (%r9), %xmm1
    
    # y[rax] is at y + rax * 8
    lea (%rcx, %rax, 0), %r9
    # Wait, rcx is y pointer! I lost track. Let me reload.
    # y is in %rcx? No, I set rcx = i. I need y in a register.
    # Let me use a different approach: load y into r8? No, r8 = z.
    # I'll just compute the address directly.
    
    # y pointer is what was in rcx before I changed it. I didn't save it.
    # Let me reload: y is at 0x50(%rbp)
    lea 0x50(%rbp), %r9
    mov (%r9), %r9                  # r9 = y
    lea (%r9, %rax, 8), %r9         # r9 = &y[j]
    movsd (%r9), %xmm2
    
    # sum += A[j][i] * y[j]
    mulpd %xmm2, %xmm1
    addpd %xmm1, %xmm0
    
    inc %rax
    jmp .Lstep2_j

.Lstep2_next_i:
    # x[i] += beta * sum + z[i]
    # sum is in xmm0
    mulpd %xmm7, %xmm0              # xmm0 = beta * sum
    # x[i] is at x + i*8, where x is at 0x48(%rbp)
    lea 0x48(%rbp), %r9
    mov (%r9), %r9
    lea (%r9, %rcx, 8), %r9
    movsd (%r9), %xmm1
    addsd %xmm0, %xmm1
    # z[i] is at z + i*8, where z is in r8
    lea (%r8, %rcx, 8), %r9
    movsd (%r9), %xmm2
    addsd %xmm2, %xmm1
    mov 0x48(%rbp), %r9
    lea (%r9, %rcx, 8), %r9
    movsd %xmm1, (%r9)
    
    inc %rcx
    jmp .Lstep2_i

.Lstep2_done:
    # ==========================================================
    # Step 3: w[i] += alpha * sum_j(A[i][j] * x[j])
    # ==========================================================
    mov $0, %rcx                    # rcx = i
.Lstep3_i:
    cmp %r12, %rcx
    jge .Lstep3_done
    
    xorpd %xmm0, %xmm0
    mov $0, %rax                    # rax = j
.Lstep3_j:
    cmp %r12, %rax
    jge .Lstep3_next_i
    
    # A[i][j] at A + (i*n + j)*8
    mov %rcx, %r9
    imul %r12, %r9
    add %rax, %r9
    lea (%r13, %r9, 8), %r9
    movsd (%r9), %xmm1
    
    # x[j] at x + j*8, x is at 0x48(%rbp)
    lea 0x48(%rbp), %r10
    mov (%r10), %r10
    lea (%r10, %rax, 8), %r10
    movsd (%r10), %xmm2
    
    mulpd %xmm2, %xmm1
    addpd %xmm1, %xmm0
    
    inc %rax
    jmp .Lstep3_j

.Lstep3_next_i:
    # w[i] += alpha * sum
    mulpd %xmm6, %xmm0
    # w[i] at w + i*8, w is in rbx
    lea (%rbx, %rcx, 8), %r9
    movsd (%r9), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%r9)
    
    inc %rcx
    jmp .Lstep3_i

.Lstep3_done:
.Lepilogue:
    movaps 88(%rbp), %xmm6
    movaps 96(%rbp), %xmm7
    
    add $16, %rsp
    pop %rdi
    pop %rsi
    pop %rdx
    pop %rcx
    pop %r8
    pop %r9
    pop %r10
    pop %r11
    pop %r12
    pop %r13
    pop %r14
    pop %r15
    pop %rbp
    ret

.size gemver, .-gemver
