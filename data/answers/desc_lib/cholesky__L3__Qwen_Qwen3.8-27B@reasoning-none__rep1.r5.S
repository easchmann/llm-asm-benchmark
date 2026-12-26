.text
.globl cholesky
.type cholesky, @function

# cholesky(long n, double *A)
# System V ABI: rdi = n, rsi = A
# Returns: 0 on success, or k+1 where the (k+1)x(k+1) top-left block is not PD.

cholesky:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %r11
    push %r10
    push %rcx
    push %rdx
    push %r8

    mov %rdi, %rbx      # rbx = n
    mov %rsi, %r12      # r12 = A (double *)

    xor %r13, %r13      # i = 0

.Li_loop:
    cmp %rbx, %r13
    jge .Lsuccess

    # i = r13
    # Compute i*n
    mov %r13, %r14
    imul %rbx, %r14     # r14 = i * n

    # Load A[i][i] = A[i*n + i]
    # address = A + (i*n + i) * 8
    lea (%r14, %r13, 8), %r15    # r15 = (i*n + i) * 8
    movsd (%r12, %r15), %xmm0    # xmm0 = A[i][i]

    # Subtract sum_{j=0}^{i-1} A[i][j]^2
    test %r13, %r13
    jz .Ldiag_done

    # j from 0 to i-1
    xor %r15, %r15
    pxor %xmm1, %xmm1

.Lsum_sq:
    cmp %r13, %r15
    jge .Lsum_sq_done

    # &A[i][j] = A + (i*n + j) * 8
    # We have r14 = i*n
    # address = A + (r14 + r15) * 8
    lea (%r14, %r15, 8), %rax   # rax = (i*n + j) * 8
    movsd (%r12, %rax), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    inc %r15
    jmp .Lsum_sq

.Lsum_sq_done:
    subsd %xmm1, %xmm0     # xmm0 = A[i][i] - sum_sq

.Ldiag_done:
    # Check if xmm0 <= 0 or NaN
    ucomisd %xmm0, %xmm0
    jp .Lfail              # NaN -> fail
    jbe .Lfail             # xmm0 <= 0 -> fail

    # Take square root
    sqrtsd %xmm0, %xmm0

    # Store back: A[i][i] = xmm0
    # Address: A + (i*n + i) * 8
    lea (%r14, %r13, 8), %rax   # rax = (i*n + i) * 8
    movsd %xmm0, (%r12, %rax)

    # ===== Compute column entries for j > i =====
    # j from i+1 to n-1
    lea (%r13, $1), %r15    # r15 = j = i + 1

.Lj_loop:
    cmp %rbx, %r15
    jge .Lj_done

    # j = r15
    # If i == 0, dot = 0
    test %r13, %r13
    jz .Lno_dot

    # Compute dot = sum_{k=0}^{i-1} A[j*n+k] * A[i*n+k]
    # r14 = i*n
    # j*n = r15 * rbx
    mov %r15, %r11
    imul %rbx, %r11         # r11 = j*n

    xor %rax, %rax          # k = 0
    pxor %xmm3, %xmm3       # dot = 0.0

.Ldot_loop:
    cmp %r13, %rax
    jge .Ldot_done

    # A[j*n + k] address: A + (r11 + rax) * 8
    lea (%r11, %rax, 8), %rcx   # rcx = (j*n + k) * 8
    movsd (%r12, %rcx), %xmm4

    # A[i*n + k] address: A + (r14 + rax) * 8
    lea (%r14, %rax, 8), %rdx   # rdx = (i*n + k) * 8
    movsd (%r12, %rdx), %xmm5

    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm3
    inc %rax
    jmp .Ldot_loop

.Ldot_done:
    # xmm3 = dot
    jmp .Ldot_end

.Lno_dot:
    pxor %xmm3, %xmm3       # dot = 0

.Ldot_end:
    # A[j][i] = (A[j][i] - dot) / A[i][i]
    # Load A[j][i]: address = A + (j*n + i) * 8
    # j*n was computed if i>0, but we need it now regardless
    mov %r15, %r11
    imul %rbx, %r11         # r11 = j*n
    lea (%r11, %r13, 8), %rax   # rax = (j*n + i) * 8
    movsd (%r12, %rax), %xmm4     # xmm4 = A[j][i]

    subsd %xmm3, %xmm4      # xmm4 = A[j][i] - dot
    divsd %xmm0, %xmm4      # xmm4 = xmm4 / A[i][i]

    # Store back
    movsd %xmm4, (%r12, %rax)

    inc %r15
    jmp .Lj_loop

.Lj_done:
    inc %r13
    jmp .Li_loop

.Lfail:
    mov %r13, %rax
    inc %rax
    jmp .Lepilogue

.Lsuccess:
    xor %eax, %eax

.Lepilogue:
    pop %r8
    pop %rdx
    pop %rcx
    pop %r10
    pop %r11
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.size cholesky, .-cholesky
