.text
.globl mm2
.type mm2, @function

mm2:
    push rbp
    push r15
    push r14
    push r13
    push r12
    push rbx
    push r10

    # Save incoming arguments
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl
    # xmm0 = alpha, xmm1 = beta
    # r8 = tmp, r9 = A, r10 = B, r11 = C, [rsp+8] = D

    movq %rdi, %r12      # ni
    movq %rsi, %r13      # nj
    movq %rdx, %r14      # nk
    movq %rcx, %r15      # nl

    # Save pointers
    movq %r8, %r11       # tmp
    movq %r9, %rbx       # A
    movq %r10, %r10      # B (already in r10)
    movq %r11, %r11      # C? Wait, r11 was tmp. Let me re-read calling convention.
    # System V: 
    # rdi, rsi, rdx, rcx, r8, r9, r10, r11
    # Function: void mm2(long ni, long nj, long nk, long nl, double alpha, double beta, double *tmp, const double *A, const double *B, const double *C, double *D)
    # Args:
    # 1: ni -> rdi
    # 2: nj -> rsi
    # 3: nk -> rdx
    # 4: nl -> rcx
    # 5: alpha -> xmm0
    # 6: beta -> xmm1
    # 7: tmp -> r8
    # 8: A -> r9
    # 9: B -> r10
    # 10: C -> r11
    # 11: D -> [rsp+8] (stack)

    # So:
    # r8 = tmp
    # r9 = A
    # r10 = B
    # r11 = C
    # D is on stack at [rsp+8]

    # Save C to a register we can use
    movq %r11, %r11      # C is already in r11
    # But r11 is non-volatile? No, r11 is caller-saved. We can use it.
    # Let's save D pointer
    movq 8(%rsp), %r11    # Oops, I just overwrote C. Let me fix.

    # Restart register allocation carefully.
    # We need: ni, nj, nk, nl, alpha, beta, tmp, A, B, C, D
    # Let's save all to stack or use callee-saved registers.

    # Callee-saved: rbx, rbp, r12, r13, r14, r15
    # We have 6 callee-saved registers. We need to store 11 values.
    # Let's put sizes in callee-saved, and pointers in caller-saved (which we must preserve if we use them, or just save to stack).

    # Actually, simpler: save everything to stack, then reload as needed.
    # Or use a mix.

    # Let's save:
    # r12 = ni
    # r13 = nj
    # r14 = nk
    # r15 = nl
    # rbx = tmp
    # rbp = A (we already pushed rbp, so we can use it if we restore at end)
    # But rbp is on stack. Let's use rbx for tmp, and save A, B, C, D to stack.

    # Actually, let's just save all pointers to the stack area we allocated.
    # RSP at entry. After 7 pushes, RSP = entry_RSP - 56.
    # D is at entry_RSP + 8.
    # So D is at RSP + 64.

    # Let's move pointers to registers we won't clobber, or save them.
    # We'll use:
    # r12 = ni
    # r13 = nj
    # r14 = nk
    # r15 = nl
    # rbx = tmp
    # r10 = A (caller-saved, but we'll save it if needed)
    # r11 = B
    # r14 is nk. Let's use rax, rcx, rdx, rdi, rsi for indexing.

    # Let me redo this properly.

    # At entry:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl
    # xmm0 = alpha, xmm1 = beta
    # r8 = tmp, r9 = A, r10 = B, r11 = C
    # [rsp+8] = D

    # After 7 pushes:
    # rsp points to saved r10
    # saved r10 at rsp
    # saved rbx at rsp+8
    # saved r12 at rsp+16
    # saved r13 at rsp+24
    # saved r14 at rsp+32
    # saved r15 at rsp+40
    # saved rbp at rsp+48
    # D at rsp+64

    movq %rdi, %r12      # ni
    movq %rsi, %r13      # nj
    movq %rdx, %r14      # nk
    movq %rcx, %r15      # nl
    movq %r8, %rbx       # tmp
    # A is in r9, B in r10, C in r11, D at rsp+64
    # But r10 is saved on stack, so we can't use r10 freely. Let's save B to a different reg.
    # Let's save A, B, C, D to stack too, to keep it simple.

    # Save A, B, C, D to stack
    movq %r9, 144(%rsp)   # A
    movq %r10, 152(%rsp)  # B
    movq %r11, 160(%rsp)  # C
    movq 8(%rsp), 168(%rsp)  # D (from original rsp+8, which is now rsp+64)

    # Save alpha and beta
    movsd %xmm0, 176(%rsp)  # alpha
    movsd %xmm1, 184(%rsp)  # beta

    # Now we have:
    # r12 = ni, r13 = nj, r14 = nk, r15 = nl
    # rbx = tmp
    # A at 144(%rsp), B at 152(%rsp), C at 160(%rsp), D at 168(%rsp)
    # alpha at 176(%rsp), beta at 184(%rsp)

    # Phase 1: tmp = A * B
    # tmp[i][j] = sum_k A[i][k] * B[k][j]
    # A is ni x nk, row-major: A[i][k] = A[i*nk + k]
    # B is nk x nj, row-major: B[k][j] = B[k*nj + j]
    # tmp is ni x nj, row-major: tmp[i][j] = tmp[i*nj + j]

    # Load alpha
    movsd 176(%rsp), %xmm2  # alpha

    xorq %rcx, %rcx
.L1i:
    # i = rcx
    # Compute base for tmp[i][0] and A[i][0]
    movq %rcx, %rax
    mulq %r13, %rax         # rax = i * nj
    salq %rax, 3            # rax = i * nj * 8 (bytes)
    leaq (%rbx,%rax), %r11  # r11 = &tmp[i][0]

    movq %rcx, %rax
    mulq %r14, %rax         # rax = i * nk
    salq %rax, 3            # rax = i * nk * 8
    movq 144(%rsp), %r10    # r10 = A
    leaq (%r10,%rax), %r10  # r10 = &A[i][0]

    # For each j in 0..nj-1
    xorq %rdx, %rdx
.L1j:
    # Compute tmp[i][j] = 0
    xorpd %xmm4, %xmm4
    # k from 0 to nk-1
    xorq %r8, %r8
.L1k:
    # Load A[i][k]
    movq %rcx, %rax
    # A[i][k] = A[i*nk + k], we have &A[i][0] in r10
    movsd (%r10,%r8,8), %xmm5  # xmm5 = A[i][k]

    # Load B[k][j]
    movq 152(%rsp), %r9      # r9 = B
    movq %r8, %rax
    mulq %r13, %rax         # rax = k * nj
    addq %rdx, %rax         # rax = k * nj + j
    salq %rax, 3            # rax = (k * nj + j) * 8
    leaq (%r9,%rax), %r9    # r9 = &B[k][j]
    movsd (%r9), %xmm6       # xmm6 = B[k][j]

    # Multiply and accumulate
    mulsd %xmm6, %xmm5      # xmm5 = A[i][k] * B[k][j]
    addsd %xmm5, %xmm4      # xmm4 += A[i][k] * B[k][j]

    incq %r8
    cmpq %r14, %r8
    jne .L1k

    # Store alpha * sum to tmp[i][j]
    mulsd %xmm2, %xmm4      # xmm4 = alpha * sum
    movsd %xmm4, (%r11,%rdx,8)  # tmp[i][j] = alpha * sum

    incq %rdx
    cmpq %r13, %rdx
    jne .L1j

    incq %rcx
    cmpq %r12, %rcx
    jne .L1i

    # Phase 2: D = tmp * C + beta * D
    # D[i][l] = sum_j tmp[i][j] * C[j][l] + beta * D[i][l]
    # tmp is ni x nj, C is nj x nl, D is ni x nl

    movsd 176(%rsp), %xmm2  # alpha
    movsd 184(%rsp), %xmm3  # beta

    xorq %rcx, %rcx
.L2i:
    # i = rcx
    # Base for tmp[i][0]
    movq %rcx, %rax
    mulq %r13, %rax         # rax = i * nj
    salq %rax, 3            # rax = i * nj * 8
    leaq (%rbx,%rax), %r11  # r11 = &tmp[i][0]

    # Base for D[i][0]
    movq 168(%rsp), %r9     # r9 = D
    movq %rcx, %rax
    mulq %r15, %rax         # rax = i * nl
    salq %rax, 3            # rax = i * nl * 8
    leaq (%r9,%rax), %r9    # r9 = &D[i][0]

    # For each l in 0..nl-1
    xorq %rdx, %rdx
.L2l:
    # Compute sum_j tmp[i][j] * C[j][l]
    xorpd %xmm4, %xmm4
    xorq %r8, %r8
.L2j:
    # Load tmp[i][j]
    movsd (%r11,%r8,8), %xmm5  # xmm5 = tmp[i][j]

    # Load C[j][l]
    movq 160(%rsp), %r10    # r10 = C
    movq %r8, %rax
    mulq %r15, %rax         # rax = j * nl
    addq %rdx, %rax         # rax = j * nl + l
    salq %rax, 3            # rax = (j * nl + l) * 8
    leaq (%r10,%rax), %r10  # r10 = &C[j][l]
    movsd (%r10), %xmm6      # xmm6 = C[j][l]

    # Multiply and accumulate
    mulsd %xmm6, %xmm5      # xmm5 = tmp[i][j] * C[j][l]
    addsd %xmm5, %xmm4      # xmm4 += tmp[i][j] * C[j][l]

    incq %r8
    cmpq %r13, %r8
    jne .L2j

    # Load old D[i][l]
    movsd (%r9,%rdx,8), %xmm6  # xmm6 = D[i][l]
    mulsd %xmm3, %xmm6          # xmm6 = beta * D[i][l]
    addsd %xmm4, %xmm6          # xmm6 = sum_j tmp[i][j]*C[j][l] + beta*D[i][l]
    movsd %xmm6, (%r9,%rdx,8)  # D[i][l] = ...

    incq %rdx
    cmpq %r15, %rdx
    jne .L2l

    incq %rcx
    cmpq %r12, %rcx
    jne .L2i

    pop r10
    pop rbx
    pop r12
    pop r13
    pop r14
    pop r15
    pop rbp
    ret

.size mm2, .-mm2
