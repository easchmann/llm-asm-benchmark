# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# C[i][j] <- beta * C[i][j] + alpha * sum_k A[i][k] * A[j][k]
# for 0 <= j <= i < n.  Upper triangle of C is left untouched.
#
# C[i][j] is at C + i*n*8 + j*8;  A[i][k] is at A + i*m*8 + k*8.
#
# GNU assembler, AT&T syntax, System V ABI, AVX (no AVX-512).
    .text
    .globl syrk
    .type  syrk, @function
syrk:
    push   %rbx
    push   %rbp
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $8, %rsp                 # restore 16-byte stack alignment

    # Persistent registers:
    #   rbx = n
    #   rbp = m*8  (A row stride in bytes)
    #   r15 = base of A
    #   r14 = base of current A row i
    #   r13 = base of current C row i
    #   r12 = i+1 (current row length / j-loop trip count)
    mov    %rdi, %rbx               # rbx = n
    mov    %rsi, %rbp
    shl    $3, %rbp                 # rbp = m*8
    mov    %rdx, %r13               # r13 = base of C row i (starts at C)
    mov    %rcx, %r15               # r15 = base of A
    mov    %rcx, %r14               # r14 = base of A row i (starts at A)
    vmovapd %xmm1, %xmm4            # xmm4 = beta (xmm0 = alpha, untouched)

    mov    $1, %r12                 # r12 = i+1

.Louter:
    # Vector-phase byte limit: floor(m/4)*32 bytes.
    mov    %rbp, %r11
    and    $-32, %r11               # r11 = (m*8) & ~31

    mov    %r15, %rdx               # rdx -> A row j, starts at row 0 (A base)
    mov    %r13, %rdi               # rdi -> &C[i][j], starts at C row base
    mov    %r12, %rsi               # rsi = j-loop countdown = i+1

.Ljloop:
    vxorps %ymm1, %ymm1, %ymm1      # zero the dot-product accumulator
    xor    %ecx, %ecx               # rcx = k byte offset

    # ---- vector phase: 4 doubles (32 bytes) per iteration ----
.Lvec:
    cmp    %r11, %rcx
    jae    .Lscal
    vmovupd (%r14,%rcx), %ymm2      # A[i][k..k+3]
    vmovupd (%rdx,%rcx), %ymm3      # A[j][k..k+3]
    vmulpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    add    $32, %rcx
    jmp    .Lvec

    # ---- scalar phase: handles m % 4 (or all of m when m < 4) ----
.Lscal:
    cmp    %rbp, %rcx
    jae    .Lreduce
    vmovsd (%r14,%rcx), %xmm2       # A[i][k]
    vmovsd (%rdx,%rcx), %xmm3       # A[j][k]
    vmulsd %xmm3, %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    add    $8, %rcx
    jmp    .Lscal

    # ---- reduce ymm1 to a scalar in the low 64 bits of xmm2 ----
.Lreduce:
    vextractf128 $1, %ymm1, %xmm2   # xmm2 = lanes 2,3
    vaddpd %xmm1, %xmm2, %xmm2      # [l0+l2, l1+l3]
    vhaddpd %xmm2, %xmm2, %xmm2     # low 64 bits = full sum

    # C[i][j] = beta*C[i][j] + alpha*sum
    vmovsd (%rdi), %xmm3
    vmulsd %xmm4, %xmm3, %xmm3      # beta * C[i][j]
    vmulsd %xmm0, %xmm2, %xmm2      # alpha * sum
    vaddsd %xmm3, %xmm2, %xmm2
    vmovsd %xmm2, (%rdi)

    add    $8, %rdi                 # next C element (contiguous in j)
    add    %rbp, %rdx               # next A row (stride m*8)
    dec    %rsi
    jne    .Ljloop

    # Advance to next row: C row base += n*8, A row base += m*8.
    mov    %rbx, %rax
    shl    $3, %rax
    add    %rax, %r13
    add    %rbp, %r14
    inc    %r12
    cmp    %rbx, %r12
    jle    .Louter

    vzeroupper
    add    $8, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbp
    pop    %rbx
    ret
    .size  syrk, .-syrk
