# void mvt(long n, double *x1, double *x2, const double *y_1,
#           const double *y_2, const double *A)
#
# x1[i] += sum_j A[i*n+j] * y_1[j]
# x2[i] += sum_j A[j*n+i] * y_2[j]
#
# x86-64 Linux, System V ABI, GNU assembler, AT&T syntax.
# AVX + FMA3 (FMA3 ships with all AVX2 CPUs). No AVX-512, no calls.

    .text
    .globl  mvt
    .type   mvt, @function

mvt:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp                    # keep 16-byte stack alignment

    # Persistent (callee-saved) state:
    #   r15 = n,  rbx = 8*n (A row stride),  rbp = y_1,  r13 = A,  r14 = y_2
    # Scratch:
    #   rsi = x1 cursor, rdx = x2 cursor, r10 = A cursor,
    #   r12 = y_1 cursor, r8 = y_2 cursor,
    #   r9 = loop1 i counter / loop2 column byte-offset,
    #   rcx, r11, rax = counters;  ymm0 = acc, ymm1/ymm2 = temps
    mov     %rdi, %r15
    mov     %rdi, %rbx
    shl     $3, %rbx                    # rbx = 8*n
    mov     %rcx, %rbp
    mov     %r9,  %r13
    mov     %r8,  %r14
    # rsi = x1, rdx = x2 (as passed)

# ---------------- LOOP 1: x1[i] += sum_j A[i*n+j]*y_1[j] ----------------
    mov     %r15, %r9
    mov     %r13, %r10
    mov     %rbp, %r12

.L1_i:
    vpxor   %xmm0, %xmm0, %xmm0
    mov     %r15, %r11
    shr     $2, %r11
    test    %r11, %r11
    jz      .L1_vec_done
.L1_vec:
    vmovupd (%r12), %ymm1              # y_1[j..j+3]
    vmovupd (%r10), %ymm2              # A[i][j..j+3]
    vfmadd231pd %ymm2, %ymm1, %ymm0    # ymm0 += ymm1*ymm2
    add     $32, %r12
    add     $32, %r10
    dec     %r11
    jnz     .L1_vec
.L1_vec_done:
    mov     %r15, %rax
    and     $3, %rax
    test    %rax, %rax
    jz      .L1_tail_done
.L1_tail:
    vmovsd  (%r10), %xmm1
    vmulsd  (%r12), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    add     $8, %r10
    add     $8, %r12
    dec     %rax
    jnz     .L1_tail
.L1_tail_done:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  (%rsi), %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi)
    add     $8, %rsi
    mov     %rbp, %r12
    dec     %r9
    jnz     .L1_i

# ---------------- LOOP 2: x2[i] += sum_j A[j*n+i]*y_2[j] ----------------
# Vectorized over blocks of 4 consecutive i, so A[j][i..i+3] is contiguous.
    mov     %r15, %rcx
    shr     $2, %rcx
    test    %rcx, %rcx
    jz      .L2_rem
    xor     %r9,  %r9                   # r9 = 32*blockindex (byte col offset)

.L2_block:
    vmovupd (%rdx), %ymm0              # x2[b..b+3]
    mov     %r14, %r8
    lea     (%r13,%r9), %r10
    mov     %r15, %r11
.L2_vec:
    vbroadcastsd (%r8), %ymm1          # y_2[j]
    vmovupd (%r10), %ymm2              # A[j][b..b+3]
    vfmadd231pd %ymm2, %ymm1, %ymm0    # ymm0 += ymm1*ymm2
    add     $8, %r8
    add     %rbx, %r10
    dec     %r11
    jnz     .L2_vec
    vmovupd %ymm0, (%rdx)
    add     $32, %rdx
    add     $32, %r9
    dec     %rcx
    jnz     .L2_block

# scalar remainder columns (n & 3)
.L2_rem:
    mov     %r15, %rcx
    and     $3, %rcx
    test    %rcx, %rcx
    jz      .L2_done
.L2_col:
    vmovsd  (%rdx), %xmm0
    lea     (%r13,%r9), %r10
    mov     %r14, %r8
    mov     %r15, %r11
.L2_j:
    vmovsd  (%r10), %xmm1
    vmulsd  (%r8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    add     %rbx, %r10
    add     $8, %r8
    dec     %r11
    jnz     .L2_j
    vmovsd  %xmm0, (%rdx)
    add     $8, %rdx
    add     $8, %r9
    dec     %rcx
    jnz     .L2_col

.L2_done:
    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   mvt, .-mvt
