    .globl mm2

.text
    .p2align 4

mm2:
    push   %rbp
    mov    %rsp, %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    # Load pointers from the stack (System V: 8 bytes of return address, then args)
    # The caller pushed the return address (8 bytes) before the 8th argument (D).
    # So the layout is:
    # [rbp+8]  = return address (actually, rbp points to the saved rbp, so [rbp+8] is the return addr? No.)
    # Let's trace:
    # Entry: rsp -> retaddr
    # push rbp: rsp -> saved_rbp, [rsp+8] = retaddr
    # mov rsp, rbp: rbp -> saved_rbp
    # push rbx: rsp -> saved_rbx, [rsp+8] = saved_rbp
    # push r12: rsp -> saved_r12, [rsp+8] = saved_rbx
    # push r13: rsp -> saved_r13, [rsp+8] = saved_r12
    # push r14: rsp -> saved_r14, [rsp+8] = saved_r13
    # push r15: rsp -> saved_r15, [rsp+8] = saved_r14
    #
    # Original rsp (at entry) = rbp + 8 (because rbp = entry_rsp - 8 after first push)
    # Wait:
    # Entry: rsp = R
    # push rbp: rsp = R-8, [R-8] = old_rbp
    # mov rsp, rbp: rbp = R-8
    # push rbx: rsp = R-16, [R-16] = rbx
    # push r12: rsp = R-24, [R-24] = r12
    # push r13: rsp = R-32, [R-32] = r13
    # push r14: rsp = R-40, [R-40] = r14
    # push r15: rsp = R-48, [R-48] = r15
    #
    # Stack layout at this point (from high to low address):
    # R+8:  D pointer (7th arg, pushed by caller? No, args 1-6 in regs, 7+ on stack)
    # R+0:  return address
    # R-8:  saved rbp
    # R-16: saved rbx
    # ...
    #
    # So the arguments on the stack (from entry rsp) are:
    # [R+0] = return address
    # [R+8] = D pointer (7th arg)
    # [R+16] = C pointer (8th arg) -- Wait, the function has 10 args.
    # Let's count:
    # 1. ni (rdi)
    # 2. nj (rsi)
    # 3. nk (rdx)
    # 4. nl (rcx)
    # 5. alpha (xmm0) -- Actually, System V passes floating point in xmm0-xmm7.
    #    Wait, the prototype is:
    #    void mm2(long ni, long nj, long nk, long nl, double alpha, double beta, double *tmp, const double *A, const double *B, const double *C, double *D)
    #    That's 11 arguments.
    #    Args 1-6: ni, nj, nk, nl, alpha, beta -> rdi, rsi, rdx, rcx, xmm0, xmm1
    #    Args 7-11: tmp, A, B, C, D -> stack
    #
    # So at entry:
    # [rsp+0] = tmp
    # [rsp+8] = A
    # [rsp+16] = B
    # [rsp+24] = C
    # [rsp+32] = D
    #
    # After our prologue (5 pushes after rbp), rsp has decreased by 5*8=40 bytes.
    # Original rsp (entry) = rbp + 8.
    # So [rbp+8] = original [rsp+0] = tmp
    # [rbp+16] = original [rsp+8] = A
    # [rbp+24] = original [rsp+16] = B
    # [rbp+32] = original [rsp+24] = C
    # [rbp+40] = original [rsp+32] = D
    #
    mov    8(%rbp), %rbx       # tmp
    mov    16(%rbp), %r12      # A
    mov    24(%rbp), %r13      # B
    mov    32(%rbp), %r14      # C
    mov    40(%rbp), %r15      # D

    mov    %rdi, %r10          # ni
    mov    %rsi, %r11          # nj
    mov    %rdx, %r9           # nk
    # rcx = nl, xmm0 = alpha, xmm1 = beta

    # PHASE 1: tmp = alpha * A * B
    xor    %r8, %r8            # i = 0
    cmp    %r10, %r8
    jae    .Lphase2

.Lp1_i:
    # rsi = &A[i][0] = A_base + i * nk * 8
    mov    %r8, %rax
    imul   %r9, %rax           # rax = i * nk
    imul   $8, %rax, %rax      # rax = i * nk * 8
    lea    (%r12, %rax), %rsi

    xor    %rax, %rax          # j = 0
    cmp    %r11, %rax
    jae    .Lp1_next_i

.Lp1_j:
    vxorpd %xmm2, %xmm2, %xmm2  # sum = 0.0
    xor    %rdx, %rdx           # k = 0
    cmp    %r9, %rdx
    jae    .Lp1_kdone

.Lp1_k:
    movsd  (%rsi, %rdx, 8), %xmm3  # A[i][k]
    # B[k][j] = B_base + k * nj * 8 + j * 8
    mov    %rdx, %rdi
    imul   %r11, %rdi           # rdi = k * nj
    imul   $8, %rdi, %rdi       # rdi = k * nj * 8
    lea    (%r13, %rdi), %rdi   # rdi = &B[k][0]
    lea    (%rdi, %rax, 8), %rdi # rdi = &B[k][j]
    movsd  (%rdi), %xmm4         # B[k][j]
    vmulsd %xmm4, %xmm3, %xmm5   # A[i][k] * B[k][j]
    vaddsd %xmm5, %xmm2, %xmm2   # sum += product
    inc    %rdx
    cmp    %r9, %rdx
    jl     .Lp1_k

.Lp1_kdone:
    vmulsd %xmm0, %xmm2, %xmm2   # sum *= alpha
    # tmp[i][j] = tmp_base + i * nj * 8 + j * 8
    mov    %r8, %rdi
    imul   %r11, %rdi            # rdi = i * nj
    imul   $8, %rdi, %rdi        # rdi = i * nj * 8
    lea    (%rbx, %rdi), %rdi    # rdi = &tmp[i][0]
    movsd  %xmm2, (%rdi, %rax, 8) # tmp[i][j] = sum
    inc    %rax
    cmp    %r11, %rax
    jl     .Lp1_j

.Lp1_next_i:
    inc    %r8
    cmp    %r10, %r8
    jl     .Lp1_i

    # PHASE 2: D = beta * D + tmp * C
.Lphase2:
    xor    %r8, %r8            # i = 0
    cmp    %r10, %r8
    jae    .Ldone

.Lp2_i:
    # rsi = &tmp[i][0] = tmp_base + i * nj * 8
    mov    %r8, %rax
    imul   %r11, %rax          # rax = i * nj
    imul   $8, %rax, %rax      # rax = i * nj * 8
    lea    (%rbx, %rax), %rsi

    xor    %rax, %rax          # j = 0
    cmp    %rcx, %rax          # rcx = nl
    jae    .Lp2_next_i

.Lp2_j:
    # D[i][j] = beta * D[i][j]
    # D[i][j] = D_base + i * nl * 8 + j * 8
    mov    %r8, %rdi
    imul   %rcx, %rdi          # rdi = i * nl
    imul   $8, %rdi, %rdi      # rdi = i * nl * 8
    lea    (%r15, %rdi), %rdi  # rdi = &D[i][0]
    movsd  (%rdi, %rax, 8), %xmm2 # D[i][j]
    vmulsd %xmm1, %xmm2, %xmm2   # D[i][j] *= beta

    xor    %rdx, %rdx          # k = 0
    cmp    %r11, %rdx          # r11 = nj
    jae    .Lp2_kdone

.Lp2_k:
    movsd  (%rsi, %rdx, 8), %xmm3  # tmp[i][k]
    # C[k][j] = C_base + k * nl * 8 + j * 8
    mov    %rdx, %rdi
    imul   %rcx, %rdi          # rdi = k * nl
    imul   $8, %rdi, %rdi      # rdi = k * nl * 8
    lea    (%r14, %rdi), %rdi  # rdi = &C[k][0]
    lea    (%rdi, %rax, 8), %rdi # rdi = &C[k][j]
    movsd  (%rdi), %xmm4         # C[k][j]
    vmulsd %xmm4, %xmm3, %xmm5   # tmp[i][k] * C[k][j]
    vaddsd %xmm5, %xmm2, %xmm2   # D[i][j] += product
    inc    %rdx
    cmp    %r11, %rdx
    jl     .Lp2_k

.Lp2_kdone:
    # D[i][j] = D_base + i * nl * 8 + j * 8
    mov    %r8, %rdi
    imul   %rcx, %rdi          # rdi = i * nl
    imul   $8, %rdi, %rdi      # rdi = i * nl * 8
    lea    (%r15, %rdi), %rdi  # rdi = &D[i][0]
    movsd  %xmm2, (%rdi, %rax, 8) # D[i][j] = result
    inc    %rax
    cmp    %rcx, %rax
    jl     .Lp2_j

.Lp2_next_i:
    inc    %r8
    cmp    %r10, %r8
    jl     .Lp2_i

.Ldone:
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret
