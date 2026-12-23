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
    lea (%r11, %r8, 8), %r11  # r11 = &A[i][i]
    movsd (%r11), %xmm0        # xmm0 = A[i][i]

    # Subtract sum_{j=0}^{i-1} A[i][j]^2
    test %r8, %r8
    jz .Ldiag_done

    xor %r9, %r9              # r9 = j
    pxor %xmm1, %xmm1         # xmm1 = 0.0 (sum of squares)

.Lsum_sq:
    cmp %r8, %r9
    jge .Lsum_sq_done
    # Load A[i][j]
    lea (%rcx, %r11, 8), %rdx # &A[i][0] again (r11 = i*n)
    # Wait, I clobbered r11. Let me recompute.
    # Actually r11 was set to i*n earlier, but then I did lea to point to A[i][i].
    # Let me recompute row base.
    # Hmm, this is getting messy. Let me use r10 for row base.
    
    # Let me restructure: use r10 = &A[i][0] computed once.
    
    # OK let me just redo this properly. I'll recompute as needed.
    # For now, &A[i][j] = rcx + (i*n + j) * 8
    mov %r8, %rdx
    imul %rbx, %rdx           # rdx = i*n
    lea (%rdx, %r9, 8), %rdx  # rdx = (i*n + j) * 8
    lea (%rcx, %rdx), %rdx    # rdx = &A[i][j]
    movsd (%rdx), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    inc %r9
    jmp .Lsum_sq

.Lsum_sq_done:
    subsd %xmm1, %xmm0        # xmm0 = A[i][i] - sum_sq

.Ldiag_done:
    # Check if xmm0 <= 0 or NaN
    ucomisd $0.0, %xmm0
    jp .Lfail                 # NaN -> fail
    jbe .Lfail                # xmm0 <= 0 -> fail

    # Take square root
    sqrtsd %xmm0, %xmm0

    # Store back: A[i][i] = xmm0
    # &A[i][i] = rcx + (i*n + i)*8
    mov %r8, %rdx
    imul %rbx, %rdx           # rdx = i*n
    lea (%rdx, %r8, 8), %rdx  # rdx = (i*n + i) * 8
    movsd %xmm0, (%rcx, %rdx)

    # ===== Compute column entries for j > i =====
    # For each j from i+1 to n-1:
    #   A[j][i] = (A[j][i] - dot(A[j][0..i-1], A[i][0..i-1])) / A[i][i]
    
    # Preload row i's lower triangle (0..i-1) - we'll reload from memory in inner loop
    # for simplicity.
    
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

.Ldot_loop:
    cmp %r8, %r10
    jge .Ldot_done
    # Load A[j][k] and A[i][k]
    # &A[j][k] = rcx + (j*n + k)*8
    # &A[i][k] = rcx + (i*n + k)*8
    mov %r9, %rdx
    imul %rbx, %rdx           # rdx = j*n
    lea (%rdx, %r10, 8), %rdx # rdx = (j*n + k)*8
    movsd (%rcx, %rdx), %xmm2 # xmm2 = A[j][k]

    mov %r8, %rdx
    imul %rbx, %rdx           # rdx = i*n
    lea (%rdx, %r10, 8), %rdx # rdx = (i*n + k)*8
    movsd (%rcx, %rdx), %xmm4 # xmm4 = A[i][k]

    mulsd %xmm4, %xmm2         # xmm2 = A[j][k] * A[i][k]
    addsd %xmm2, %xmm3         # xmm3 += ...
    inc %r10
    jmp .Ldot_loop

.Ldot_done:
    # xmm3 = dot
    jmp .Ldot_loaded

.Ldot_zero:
    pxor %xmm3, %xmm3         # dot = 0
    # fall through to Ldot_loaded

.Ldot_loaded:
    # Load A[j][i]
    # &A[j][i] = rcx + (j*n + i)*8
    mov %r9, %rdx
    imul %rbx, %rdx           # rdx = j*n
    lea (%rdx, %r8, 8), %rdx  # rdx = (j*n + i)*8
    movsd (%rcx, %rdx), %xmm2 # xmm2 = A[j][i]

    # xmm2 = A[j][i] - dot
    subsd %xmm3, %xmm2

    # xmm2 = xmm2 / A[i][i]  (A[i][i] is in xmm0)
    divsd %xmm0, %xmm2

    # Store A[j][i]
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
