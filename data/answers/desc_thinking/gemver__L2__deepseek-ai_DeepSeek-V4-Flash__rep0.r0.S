.text
.globl gemver
.type gemver, @function

gemver:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $64, %rsp          # local storage for saving some pointers/values

    # Save parameters in registers
    mov %rdi, %r8           # n
    movsd %xmm0, -8(%rbp)   # alpha
    movsd %xmm1, -16(%rbp)  # beta
    mov %rdx, %r9           # A
    mov %rcx, %r10          # u1
    mov %r8, %r11           # save n

    # Need to save more arguments (v1, u2, v2, w, x, y, z) - they are passed on stack per SysV
    # Stack layout at entry (after return addr):
    #  0(%rsp) = rdi, 8(%rsp) = rsi, 16(%rsp) = rdx, 24(%rsp) = rcx
    #  32(%rsp) = r8, 40(%rsp) = r9
    # After push rbp (8 bytes): 40(%rsp) = r9, 48(%rsp) = r8, ...
    # Actually let's just directly read from the stack with known offsets.

    # After pushing 6 regs (48 bytes) + 64 bytes = 112 bytes local = 160 bytes from original rsp
    # Original rsp + 8 (return addr) + 48 (push) + 64 (sub) = offset to parameters
    # Let's just compute: stack args are at: 16(%rsp) after sub (relative to current rsp)
    # We'll adjust after all pushes.

    # Stack layout after prologue:
    # rbp-8: alpha
    # rbp-16: beta
    # rbp-24: saved u1
    # rbp-32: saved v1
    # rbp-40: saved u2
    # rbp-48: saved v2
    # rbp-56: saved w
    # rbp-64: saved x
    # rbp-72: saved y
    # rbp-80: saved z
    # But we only have 64 bytes sub, need more space. Let's use callee-saved regs:
    # r12 = v1
    # r13 = u2
    # r14 = v2
    # r15 = w
    # rbx = x
    # Also need y and z - save to stack with more space.

    # Let's restructure: use more stack.
    # We'll allocate 112 bytes for locals (7 pointers = 56 bytes + 2 doubles = 16 + padding = 72 bytes, but okay)

    # Instead, let's use callee-saved regs for all pointers:
    # r8  = n
    # r9  = A
    # r10 = u1
    # rbx = v1
    # r12 = u2
    # r13 = v2
    # r14 = w
    # r15 = x
    # Save y, z on stack (since we run out of callee-saved)
    # r11 saved on stack too.

    mov %r8, %r11           # save n
    mov %r9, %r9            # A already in r9
    mov %r10, %r10          # u1

    # Load remaining arguments from stack (after prologue)
    # After pushes (6 pushes = 48 bytes) + sub 64 = 112 bytes from entry rsp
    # Entry: rsp -> return addr
    # After 6 pushes: rsp-48 -> return addr - 48? No: pushes decrement rsp, so after 6 pushes, rsp = entry_rsp - 48
    # Then sub 64: rsp = entry_rsp - 112
    # So stack args are at: entry_rsp+8 (return addr) + 48 (pushes) + 0 (since sub doesn't move relative) => entry_rsp+8? 
    # Actually: original parameters on stack at entry are at rsp+8 (after return addr). 
    # After pushes, those parameters are at (current rsp + 48 + 8) = current rsp + 56.
    # After sub 64, they are at (current rsp + 64 + 56) = current rsp + 120.
    # Let's just compute from rbp: rbp = entry_rsp - 48 (after 6 pushes) - 64 (sub) = entry_rsp - 112.
    # So stack args are at rbp + 112 + 8? Actually they were at entry_rsp+8, so now at rbp+112+8 = rbp+120.
    # But we can index directly: 

    # The stack arguments in SysV are: v1, u2, v2, w, x, y, z (in that order)
    # They are at: 16(%rbp) after pushes? Let's recalc properly.

    # At entry: rsp points to return address. Parameters: 
    # 8(rsp) = rdi, 16(rsp) = rsi, 24(rsp) = rdx, 32(rsp) = rcx, 40(rsp) = r8, 48(rsp) = r9
    # After pushes (6 * 8 = 48): rsp = entry_rsp - 48, so parameters are now at:
    # 8+48=56(rsp), 16+48=64(rsp), etc. → 56,64,72,80,88,96 offset from current rsp.
    # After sub 64: rsp = entry_rsp - 112, so those are now at 56+64=120, 64+64=128, etc.
    # But rbp = entry_rsp - 48 - 64 = entry_rsp - 112, so those are at rbp+120, rbp+128, ..., rbp+120+6*8=rbp+168.
    # So:
    # v1 = 120(%rbp)
    # u2 = 128(%rbp)
    # v2 = 136(%rbp)
    # w  = 144(%rbp)
    # x  = 152(%rbp)
    # y  = 160(%rbp)
    # z  = 168(%rbp)

    # Load them into callee-saved where possible and save y,z to stack
    mov 120(%rbp), %rbx       # v1
    mov 128(%rbp), %r12       # u2
    mov 136(%rbp), %r13       # v2
    mov 144(%rbp), %r14       # w
    mov 152(%rbp), %r15       # x
    mov 160(%rbp), %r10       # temporarily use r10 for y (we'll save)
    mov %r10, -24(%rbp)       # save y
    mov 168(%rbp), %r10       # z
    mov %r10, -32(%rbp)       # save z

    # Now we have: r8=n, r9=A, r10=u1, rbx=v1, r12=u2, r13=v2, r14=w, r15=x
    # and -24(%rbp)=y, -32(%rbp)=z

    # ========== STEP 1: A = A + u1*v1' + u2*v2' ==========
    # For each i in 0..n-1:
    #   For each j: A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
    # We'll loop over rows and columns with vectorization.

    xor %rsi, %rsi             # i = 0
.L1_row_loop:
    cmp %r8, %rsi
    jge .L1_done

    # Compute base pointer for row i in A
    mov %rsi, %rax
    imul %r8, %rax              # i*n
    lea (%r9,%rax,8), %rdi      # &A[i*n]

    # Load u1[i] and u2[i] (scalars)
    movsd (%r10,%rsi,8), %xmm0  # u1[i]
    movsd (%r12,%rsi,8), %xmm1  # u2[i]

    # Broadcast to ymm (AVX): use vbroadcastsd
    vbroadcastsd %xmm0, %ymm2   # ymm2 = u1[i] repeated
    vbroadcastsd %xmm1, %ymm3   # ymm3 = u2[i] repeated

    xor %rdx, %rdx              # j = 0
.L1_col_loop:
    # Check remaining elements
    mov %r8, %rcx
    sub %rdx, %rcx              # n - j
    cmp $4, %rcx
    jl .L1_scalar

    # Vectorized: load 4 doubles from v1[j], v2[j], A[j]
    vmovupd (%rbx,%rdx,8), %ymm4   # v1[j..j+3]
    vmovupd (%r13,%rdx,8), %ymm5   # v2[j..j+3]
    vmovupd (%rdi,%rdx,8), %ymm6   # A[i*n+j..j+3]

    vmulpd %ymm2, %ymm4, %ymm7     # u1[i]*v1[j]
    vmulpd %ymm3, %ymm5, %ymm8     # u2[i]*v2[j]
    vaddpd %ymm8, %ymm7, %ymm7     # sum
    vaddpd %ymm7, %ymm6, %ymm6     # A += sum

    vmovupd %ymm6, (%rdi,%rdx,8)   # store back

    add $4, %rdx
    jmp .L1_col_loop

.L1_scalar:
    cmp %r8, %rdx
    jge .L1_next_row
    # scalar code for 1-3 remaining
    movsd (%rbx,%rdx,8), %xmm4
    mulsd %xmm0, %xmm4            # u1[i]*v1[j]
    movsd (%r13,%rdx,8), %xmm5
    mulsd %xmm1, %xmm5            # u2[i]*v2[j]
    addsd %xmm5, %xmm4
    movsd (%rdi,%rdx,8), %xmm6
    addsd %xmm4, %xmm6
    movsd %xmm6, (%rdi,%rdx,8)
    inc %rdx
    jmp .L1_scalar

.L1_next_row:
    inc %rsi
    jmp .L1_row_loop

.L1_done:
    # ========== STEP 2: x = x + beta * A^T * y + z ==========
    # Compute A^T * y: for each j, sum_i A[i*n+j] * y[i]
    # Then x[j] = x[j] + beta * (sum_i A[i*n+j]*y[i]) + z[j]

    # Load beta into xmm0 (we have beta stored at -16(%rbp))
    movsd -16(%rbp), %xmm0      # beta
    vbroadcastsd %xmm0, %ymm0   # beta in ymm0

    # Load y pointer
    mov -24(%rbp), %r10         # y

    xor %rsi, %rsi              # j = 0
.L2_j_loop:
    cmp %r8, %rsi
    jge .L2_done

    # sum = 0.0
    xorpd %xmm1, %xmm1          # sum scalar (will use xmm1)
    xor %rdx, %rdx              # i = 0

.L2_i_loop:
    # A[i*n + j] = A[i*n + j] (row-major)
    # Compute index = i*n + j
    mov %rdx, %rax
    imul %r8, %rax              # i*n
    add %rsi, %rax              # + j
    movsd (%r9,%rax,8), %xmm2   # A[i*n+j]
    movsd (%r10,%rdx,8), %xmm3  # y[i]
    mulsd %xmm3, %xmm2          # A*y[i]
    addsd %xmm2, %xmm1          # sum +=
    inc %rdx
    cmp %r8, %rdx
    jl .L2_i_loop

    # Now x[j] = x[j] + beta*sum + z[j]
    movsd -32(%rbp), %xmm2      # z pointer? No, we need z[j]
    # z stored at -32(%rbp) is the pointer, not value. Load pointer from there.
    mov -32(%rbp), %r11         # z pointer
    movsd (%r11,%rsi,8), %xmm3  # z[j]
    mulsd %xmm0, %xmm1          # beta*sum
    addsd %xmm3, %xmm1          # beta*sum + z[j]
    movsd (%r15,%rsi,8), %xmm2  # x[j]
    addsd %xmm1, %xmm2          # x[j] + result
    movsd %xmm2, (%r15,%rsi,8)  # store back

    inc %rsi
    jmp .L2_j_loop

.L2_done:

    # ========== STEP 3: w = w + alpha * A * x ==========
    # For each i: w[i] += alpha * sum_j A[i*n+j] * x[j]

    movsd -8(%rbp), %xmm0       # alpha
    vbroadcastsd %xmm0, %ymm0   # alpha in ymm0

    xor %rsi, %rsi              # i = 0
.L3_i_loop:
    cmp %r8, %rsi
    jge .L3_done

    # sum = 0
    xorpd %xmm1, %xmm1          # scalar sum

    # Compute base address of row i
    mov %rsi, %rax
    imul %r8, %rax
    lea (%r9,%rax,8), %rdi      # &A[i*n]

    xor %rdx, %rdx              # j = 0
.L3_j_loop:
    cmp %r8, %rdx
    jge .L3_store

    movsd (%rdi,%rdx,8), %xmm2  # A[i*n+j]
    movsd (%r15,%rdx,8), %xmm3  # x[j]
    mulsd %xmm3, %xmm2          # A*x
    addsd %xmm2, %xmm1          # sum +=

    inc %rdx
    jmp .L3_j_loop

.L3_store:
    mulsd %xmm0, %xmm1          # alpha*sum
    movsd (%r14,%rsi,8), %xmm2  # w[i]
    addsd %xmm1, %xmm2
    movsd %xmm2, (%r14,%rsi,8)  # w[i] = ...

    inc %rsi
    jmp .L3_i_loop

.L3_done:

    # Restore callee-saved registers and return
    add $64, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
.size gemver, .-gemver
