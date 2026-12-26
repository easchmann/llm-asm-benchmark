# void mvt(long n, double *x1, double *x2, const double *y_1,
#          const double *y_2, const double *A)
#
# System V AMD64, GNU as, AT&T syntax.
# rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
#
# Half 1 (rows):    x1[i] += sum_j A[i*n+j]   * y_1[j]   (AVX 256-bit, unit stride)
# Half 2 (columns): x2[i] += sum_j A[j*n+i]   * y_2[j]   (scalar, stride 8n bytes)

    .text
    .globl mvt
    .type  mvt, @function
mvt:
    push   %rbx
    push   %r15
    push   %r14
    push   %r13
    sub    $8, %rsp                 # keep rsp 16-byte aligned as an invariant

    mov    %rdi, %rbx               # rbx = n (persists for the whole function)
    mov    %r9,  %r14               # r14 = A base pointer
    lea    (,%rbx,8), %r9           # r9  = row stride in bytes = 8*n
    mov    %rbx, %r15
    shr    $3, %r15                 # r15 = vector inner trip count = n >> 3
    mov    %rbx, %rax
    and    $7, %rax                 # rax = t = n & 7 (tail count, constant per row)
    mov    %rbx, %r10               # r10 = outer counter for half 1
    mov    %r14, %rdi               # rdi = base of current row of A

# ------------------------------------------------------------------ half 1 ---
.Lrow_loop:
    vpxor  %xmm0, %xmm0, %xmm0     # acc A (zeroes full ymm0)
    vpxor  %xmm1, %xmm1, %xmm1     # acc B
    vpxor  %xmm5, %xmm5, %xmm5     # tail scalar accumulator
    mov    %rcx, %r13               # r13 = y_1 walker (reset per row)
    mov    %r15, %r11
    test   %r11, %r11
    jz     .Ltail4
.Lvloop:
    vmovupd (%rdi), %ymm2
    vmulpd  (%r13), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovupd 32(%rdi), %ymm3
    vmulpd  32(%r13), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    add    $64, %rdi
    add    $64, %r13
    dec    %r11
    jnz    .Lvloop
.Ltail4:
    cmp    $4, %rax
    jb     .Lscalar_pre
    vmovupd (%rdi), %ymm2
    vmulpd  (%r13), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    add    $32, %rdi
    add    $32, %r13
    mov    %rax, %r11
    and    $3, %r11                 # remaining scalar count = t - 4 = t & 3
    jmp    .Lscalar_test
.Lscalar_pre:
    mov    %rax, %r11
.Lscalar_test:
    test   %r11, %r11
    jz     .Lreduce
.Lscalar:
    vmovsd (%rdi), %xmm4
    vmulsd (%r13), %xmm4, %xmm4
    vaddsd %xmm4, %xmm5, %xmm5
    add    $8, %rdi
    add    $8, %r13
    dec    %r11
    jnz    .Lscalar
.Lreduce:
    vextractf128 $1, %ymm0, %xmm2
    vaddpd %xmm2, %xmm0, %xmm0     # (L0+L2, L1+L3)
    vextractf128 $1, %ymm1, %xmm2
    vaddpd %xmm2, %xmm1, %xmm1     # (M0+M2, M1+M3)
    vaddpd %xmm1, %xmm0, %xmm0     # (A, B)
    vpermilpd $1, %xmm0, %xmm1     # (B, A)
    vaddpd %xmm1, %xmm0, %xmm0     # lane 0 = full 8-element dot product
    vaddsd %xmm5, %xmm0, %xmm0     # add scalar tail sum
    vaddsd (%rsi), %xmm0, %xmm0    # add incoming x1[i]
    vmovsd %xmm0, (%rsi)           # store x1[i]
    add    $8, %rsi                 # next x1 element
    dec    %r10
    jnz    .Lrow_loop
# rdi has advanced by exactly n*8 bytes per row, ending at the next row base

# ------------------------------------------------------------------ half 2 ---
    mov    %rbx, %r10               # reset outer counter
.Lcol_loop:
    vpxor  %xmm0, %xmm0, %xmm0     # column accumulator
    mov    %r8,  %r13               # r13 = y_2 walker (reset per column)
    mov    %r14, %r11               # r11 = running column pointer, A + i*8
    mov    %rbx, %rcx               # inner counter = n
.Lcs_loop:
    vmovsd (%r11), %xmm1           # A[j][i]
    vmulsd (%r13), %xmm1, %xmm1    # * y_2[j]
    vaddsd %xmm1, %xmm0, %xmm0
    add    %r9, %r11                # advance one row: + 8*n bytes
    add    $8, %r13                 # next y_2 element
    dec    %rcx
    jnz    .Lcs_loop
    vaddsd (%rdx), %xmm0, %xmm0    # add incoming x2[i]
    vmovsd %xmm0, (%rdx)           # store x2[i]
    add    $8, %rdx                 # next x2 element
    add    $8, %r14                 # next column base: A + (i+1)*8
    dec    %r10
    jnz    .Lcol_loop

    vzeroupper
    add    $8, %rsp
    pop    %r13
    pop    %r14
    pop    %r15
    pop    %rbx
    ret
    .size  mvt, .-mvt
