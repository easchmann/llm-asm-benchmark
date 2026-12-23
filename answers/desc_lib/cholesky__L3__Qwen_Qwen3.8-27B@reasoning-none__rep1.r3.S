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

    mov %rdi, %rbx      # rbx = n
    mov %rsi, %r12      # r12 = A (double *)

    xor %r13, %r13      # i = 0

.Li_loop:
    cmp %rbx, %r13
    jge .Lsuccess

    # i = r13
    # Compute i*n
    mov %r13, %r14
    imul %rbx, %r14        # r14 = i * n

    # Load A[i][i] = A[i*n + i]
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
    # We have i*n in... we need it. Recompute or save.
    # Let me save i*n before the loop
    # Actually, I can use the fact that r14 = i*n, but we modified it.
    # Let me restructure: save i*n in a register we keep.

    # This is getting complicated. Let me use a different register scheme.
    # For now, recompute i*n each iteration (wasteful but correct)
    mov %r13, %rax
    imul %rbx, %rax        # rax = i * n
    lea (%rax, %r15, 8), %rax   # rax = (i*n + j) * 8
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
    # Recompute address
    mov %r13, %rax
    imul %rbx, %rax
    lea (%rax, %r13, 8), %rax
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
    # Precompute base indices
    mov %r13, %rax
    imul %rbx, %rax         # rax = i*n
    mov %rax, %r14          # r14 = i*n

    mov %r15, %rax
    imul %rbx, %rax         # rax = j*n
    mov %rax, %r11          # r11 = j*n (but r11 not saved!)

    # I keep running into the issue of not having enough saved registers.
    # Let me save r11 too.

    # OK, I need to just commit to saving all the general registers I might need.
    # Let me restart the whole thing with rbp, rbx, r12, r13, r14, r15 all saved.

    # For now, let me just use a simpler approach: don't precompute, compute address each time.

    xor %rax, %rax          # k = 0
    pxor %xmm3, %xmm3       # dot = 0.0

.Ldot_loop:
    cmp %r13, %rax
    jge .Ldot_done

    # A[j*n + k]
    mov %r15, %rcx
    imul %rbx, %rcx
    add %rax, %rcx          # rcx = j*n + k
    lea (%r12, %rcx, 8), %rcx
    movsd (%rcx), %xmm4

    # A[i*n + k]
    mov %r13, %rdx
    imul %rbx, %rdx
    add %rax, %rdx          # rdx = i*n + k
    lea (%r12, %rdx, 8), %rdx
    movsd (%rdx), %xmm5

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
    # Load A[j][i]
    mov %r15, %rax
    imul %rbx, %rax
    add %r13, %rax          # rax = j*n + i
    lea (%r12, %rax, 8), %rax
    movsd (%rax), %xmm4     # xmm4 = A[j][i]

    subsd %xmm3, %xmm4      # xmm4 = A[j][i] - dot
    divsd %xmm0, %xmm4      # xmm4 = xmm4 / A[i][i]

    # Store back
    movsd %xmm4, (%rax)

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
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.size cholesky, .-cholesky
