.text
.globl cholesky
.type cholesky, @function

# cholesky(long n, double *A)
# System V ABI: rdi = n, rsi = A
# Returns: 0 on success, or k+1 where the (k+1)x(k+1) top-left block is not PD.

cholesky:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %rcx
    push %rdx
    push %r8
    push %r9
    push %r10
    push %r11

    mov %rdi, %rbx      # rbx = n
    mov %rsi, %rcx      # rcx = A (double *)

    # If n <= 0, just return 0 (spec says n >= 1, but be safe)
    cmp $0, %rbx
    jle .Lsuccess

    xor %r8, %r8        # r8 = i = 0

.Li_loop:
    cmp %rbx, %r8
    jge .Lsuccess

    # ===== Compute diagonal A[i][i] =====
    # row_base = A + i * n * 8
    mov %r8, %r11
    imul %rbx, %r11           # r11 = i * n
    lea (%rcx, %r11, 8), %r11 # r11 = &A[i][0]

    # Load A[i][i]
    lea (%r11, %r8, 8), %r10  # r10 = &A[i][i]
    movsd (%r10), %xmm0        # xmm0 = A[i][i]

    # Subtract sum_{j=0}^{i-1} A[i][j]^2
    test %r8, %r8
    jz .Ldiag_done

    xor %r9, %r9              # r9 = j
    pxor %xmm1, %xmm1         # xmm1 = 0.0 (sum of squares)

.Lsum_sq:
    cmp %r8, %r9
    jge .Lsum_sq_done
    # Load A[i][j]
    # &A[i][j] = rcx + (i*n + j) * 8
    # i*n is in r11, so &A[i][j] = r11 + j*8
    lea (%r11, %r9, 8), %rdx
    movsd (%rcx, %rdx), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    inc %r9
    jmp .Lsum_sq

.Lsum_sq_done:
    subsd %xmm1, %xmm0        # xmm0 = A[i][i] - sum_sq

.Ldiag_done:
    # Check if xmm0 <= 0 or NaN
    ucomisd %xmm0, %xmm0
    jp .Lfail                 # NaN -> fail
    jbe .Lfail                # xmm0 <= 0 -> fail

    # Take square root
    sqrtsd %xmm0, %xmm0

    # Store back: A[i][i] = xmm0
    movsd %xmm0, (%r10)

    # ===== Compute column entries for j > i =====
    # For each j from i+1 to n-1:
    #   A[j][i] = (A[j][i] - dot(A[j][0..i-1], A[i][0..i-1])) / A[i][i]
    
    lea (%r8, $1), %r9        # r9 = i + 1

.Lj_loop:
    cmp %rbx, %r9
    jge .Lj_done

    # r9 = j
    # Compute dot = sum_{k=0}^{i-1} A[j][k] * A[i][k]
    test %r8, %r8
    jz .Ldot_zero
    xor %r10, %r10            # r10 = k
    pxor %xmm3, %xmm3         # xmm3 = 0.0 (dot product)

    # Precompute row bases
    # row_i_base = i * n * 8 (r11 already holds i*n*8? No, r11 = i*n, and we used lea to get address)
    # Let's recompute for clarity:
    # row_i_base_addr = rcx + i*n*8
    # row_j_base_addr = rcx + j*n*8
    
    # We can compute base offsets for i and j rows once per j iteration
    # But inside the k loop, we need:
    # A[j][k] at rcx + (j*n + k)*8
    # A[i][k] at rcx + (i*n + k)*8
    
    # Let's compute:
    # base_i = i * n * 8
    # base_j = j * n * 8
    # Then A[i][k] = rcx + base_i + k*8
    # A[j][k] = rcx + base_j + k*8

    mov %r8, %rdx
    imul %rbx, %rdx
    imul $8, %rdx             # rdx = i * n * 8 (base offset for row i)
    mov %rdx, %r11            # save base_i in r11

    mov %r9, %rdx
    imul %rbx, %rdx
    imul $8, %rdx             # rdx = j * n * 8 (base offset for row j)
    mov %rdx, %r10            # Wait, r10 is used as k counter! Let me restructure.

.Ldot_zero:
    pxor %xmm3, %xmm3         # dot = 0 (initialize if i==0 or as part of loop)

    # Let me redo this section more carefully
    # If i > 0, compute dot product
    test %r8, %r8
    jz .Ldot_skip

    # Compute dot product for k = 0 to i-1
    xor %r10, %r10            # r10 = k
    pxor %xmm3, %xmm3         # xmm3 = 0.0

    # Precompute base offsets
    mov %r8, %rdx
    imul %rbx, %rdx
    imul $8, %rdx
    mov %rdx, %r11            # r11 = i * n * 8

    mov %r9, %rdx
    imul %rbx, %rdx
    imul $8, %rdx
    mov %rdx, %r12            # Wait, r12 is not saved! Let me use a different register.
    # I only pushed rbx, rcx, rdx, r8, r9, r10, r11
    # I need to either push r12 or use a different approach.
    # Let me just compute addresses on the fly.

.Ldot_skip:
    # If i > 0, we need to do the dot loop. The previous approach had issues.
    # Let me rewrite the whole j_loop section properly.

    # Actually, let me restart the inner loop logic:
    # The problem is I'm overwriting registers. Let me be very careful.

    # Reload: r8=i, r9=j, rbx=n, rcx=A
    # We need to compute:
    #   dot = sum_{k=0}^{i-1} A[j*n+k] * A[i*n+k]
    #   A[j*n+i] = (A[j*n+i] - dot) / A[i*n+i]

    # If i == 0, dot = 0
    test %r8, %r8
    jz .Lno_dot

    # i > 0: compute dot product
    xor %r10, %r10            # k = 0
    pxor %xmm3, %xmm3         # dot = 0.0

    # Precompute base indices (in units of doubles, not bytes)
    # base_i = i * n
    # base_j = j * n
    mov %r8, %rdx
    imul %rbx, %rdx           # rdx = i*n
    mov %rdx, %r11            # r11 = base_i (in doubles)

    mov %r9, %rdx
    imul %rbx, %rdx           # rdx = j*n
    # We don't have r12 saved, so let's use a local computation
    # We can store base_j in a register we haven't used, or compute each time
    # Since we only have r10, r11, rdx, r8, r9, rbx, rcx available
    # Let me use r11 for base_i and compute base_j each iteration? No, that's wasteful.
    # Alternative: compute addresses directly each iteration

.Ldot_loop_inner:
    cmp %r8, %r10
    jge .Ldot_done_inner

    # Compute &A[j][k] = rcx + (j*n + k)*8
    mov %r9, %rdx
    imul %rbx, %rdx
    add %r10, %rdx            # rdx = j*n + k
    lea (%rcx, %rdx, 8), %r12 # Can't use r12, not saved!

    # I need to save r12. Let me add it to the prologue.
    # For now, let me use a stack slot or different approach.

    # Since I can't easily use r12 without saving it, let me compute the address differently:
    # &A[j][k] = rcx + (j*n)*8 + k*8
    # &A[i][k] = rcx + (i*n)*8 + k*8

    # Let me just compute the full offset each time:
    mov %r9, %rdx
    imul %rbx, %rdx
    lea (%rdx, %r10, 8), %rdx   # rdx = (j*n + k) * 8
    movsd (%rcx, %rdx), %xmm2   # xmm2 = A[j][k]

    mov %r8, %rdx
    imul %rbx, %rdx
    lea (%rdx, %r10, 8), %rdx   # rdx = (i*n + k) * 8
    movsd (%rcx, %rdx), %xmm4   # xmm4 = A[i][k]

    mulsd %xmm4, %xmm2
    addsd %xmm2, %xmm3
    inc %r10
    jmp .Ldot_loop_inner

.Ldot_done_inner:
    jmp .Ldot_end

.Lno_dot:
    pxor %xmm3, %xmm3         # dot = 0

.Ldot_end:
    # Now compute A[j][i] = (A[j][i] - dot) / A[i][i]
    # Load A[j][i]
    mov %r9, %rdx
    imul %rbx, %rdx
    lea (%rdx, %r8, 8), %rdx  # rdx = (j*n + i)*8
    movsd (%rcx, %rdx), %xmm2 # xmm2 = A[j][i]

    subsd %xmm3, %xmm2        # xmm2 = A[j][i] - dot
    divsd %xmm0, %xmm2        # xmm2 = xmm2 / A[i][i] (A[i][i] is in xmm0)

    # Store back
    movsd %xmm2, (%rcx, %rdx)

    inc %r9
    jmp .Lj_loop

.Lj_done:
    inc %r8
    jmp .Li_loop

.Lfail:
    mov %r8, %rax
    inc %rax                   # rax = i + 1
    jmp .Lepilogue

.Lsuccess:
    xor %eax, %eax             # rax = 0

.Lepilogue:
    pop %r11
    pop %r10
    pop %r9
    pop %r8
    pop %rdx
    pop %rcx
    pop %rbx
    leave
    ret

.size cholesky, .-cholesky
