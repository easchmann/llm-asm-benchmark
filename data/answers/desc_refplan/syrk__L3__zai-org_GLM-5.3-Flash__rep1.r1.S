# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# C[i][j] = beta*C[i][j] + alpha * sum_k A[i][k]*A[j][k],  for 0 <= j <= i < n.
# C: n x n row-major, A: n x m row-major. Upper triangle of C untouched.
#
# GNU assembler, AT&T syntax, System V ABI. Uses AVX (256-bit for the bulk
# dot products, 128-bit for the scalar tail and updates).

    .text
    .globl  syrk
    .type   syrk, @function
syrk:
    push    %rbx                    # callee-saved

    # rdi = n, rsi = m, rdx = C, rcx = A, xmm0 = alpha, xmm1 = beta
    mov     %rsi,  %rbx
    and     $-4,   %rbx             # rbx = m rounded down to a multiple of 4

    mov     %rdx,  %r9              # r9 = current row of C (starts at C)
    mov     %rcx,  %r8              # r8 = row i of A (starts at A)
    xor     %edx,  %edx             # rdx = i = 0 (rdx = C no longer needed)

.Li_loop:                           # ---- for each row i ----
    mov     %rcx,  %r10             # r10 = row j of A, restarts at A each row
    xor     %r11d, %r11d            # r11 = j = 0

.Lj_loop:                           # ---- for j = 0 .. i ----
    vxorpd  %ymm2, %ymm2, %ymm2    # ymm2 = vector accumulator (4 doubles)
    xor     %eax,  %eax             # rax = k = 0

    # ---- vector part: k < (m & -4), 4 doubles at a time ----
.Lv_loop:
    cmp     %rbx,  %rax
    jae     .Lreduce
    vmovupd (%r8,%rax,8),  %ymm3           # A[i][k..k+3]
    vmulpd  (%r10,%rax,8), %ymm3, %ymm3    # * A[j][k..k+3]
    vaddpd  %ymm3, %ymm2, %ymm2
    add     $4,    %rax
    jmp     .Lv_loop

    # ---- reduce the 4 double lanes of the accumulator to lane 0 ----
.Lreduce:
    vextractf128 $1, %ymm2, %xmm3   # xmm3 = [p2, p3]
    vextractf128 $0, %ymm2, %xmm2   # xmm2 = [p0, p1]
    vaddpd  %xmm3, %xmm2, %xmm2     # xmm2 = [p0+p2, p1+p3]
    vhaddpd %xmm2, %xmm2, %xmm2     # xmm2[0] = (p0+p2) + (p1+p3) = full sum

    # ---- scalar tail: k < m ----
.Ls_loop:
    cmp     %rsi,  %rax
    jae     .Lupdate
    vmovsd  (%r8,%rax,8),  %xmm3           # A[i][k]
    vmulsd  (%r10,%rax,8), %xmm3, %xmm3    # * A[j][k]
    vaddsd  %xmm3, %xmm2, %xmm2
    inc     %rax
    jmp     .Ls_loop

    # ---- C[i][j] = beta*C[i][j] + alpha*d ----
.Lupdate:
    vmulsd  %xmm0, %xmm2, %xmm2    # alpha * d
    vmovsd  (%r9,%r11,8),  %xmm3   # C[i][j]
    vmulsd  %xmm1, %xmm3, %xmm3    # * beta
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9,%r11,8)    # store back

    lea     (%r10,%rsi,8), %r10    # next row j of A: += 8*m
    inc     %r11
    cmp     %rdx,  %r11            # j <= i ?
    jbe     .Lj_loop

    # next row i
    lea     (%r9,%rdi,8),  %r9     # C row += 8*n
    lea     (%r8,%rsi,8),  %r8     # A row i += 8*m
    inc     %rdx
    cmp     %rdi,  %rdx            # i < n ?
    jb      .Li_loop

    vzeroupper
    pop     %rbx
    ret
.Lend:
    .size   syrk, .Lend-syrk
