# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
# A: n x m row-major, A[i*m + j]
# s[m] = 0 initially, then s[j] += r[i] * A[i][j] per row
# q[i] = sum_j A[i][j] * p[j]
# Uses AVX (256-bit integer-free double path). No AVX-512.

    .text
    .globl  bicg
    .type   bicg, @function

# System V args:
#   m  -> rdi
#   n  -> rsi
#   A  -> rdx  (row pointer, advances 8*m per row)
#   s  -> rcx
#   q  -> r8   (advances 8 per row)
#   p  -> r9
#   r  -> 8(%rsp) -> loaded into r10 (advances 8 per row)
# rax = column index j, r11 = m & -4 (vector bound)
# ymm2 = dot product accumulator, ymm3 = r[i] broadcast
# ymm4, ymm5, ymm6 = temporaries

bicg:
    movq    8(%rsp), %r10           # r10 = r

    # ---- clear s[0..m-1] ----
    movq    %rdi, %r11
    andq    $-4, %r11               # r11 = m rounded down to multiple of 4
    xorl    %eax, %eax
    vxorps  %ymm0, %ymm0, %ymm0     # ymm0 = four zeros
.Lclear_vec:
    cmpq    %r11, %rax
    jae     .Lclear_tail
    vmovupd %ymm0, (%rcx,%rax,8)    # s[j..j+3] = 0
    addq    $4, %rax
    jmp     .Lclear_vec
.Lclear_tail:
    cmpq    %rdi, %rax              # tail while j < m
    jae     .Lclear_done
    vmovsd  %xmm0, (%rcx,%rax,8)    # s[j] = 0
    incq    %rax
    jmp     .Lclear_tail
.Lclear_done:

    # ---- per-row loop (n rows) ----
.Lrow:
    vxorps  %ymm2, %ymm2, %ymm2     # dot product accumulator = 0
    vbroadcastsd (%r10), %ymm3      # ymm3 = r[i] in all lanes

    # vector part: j = 0 .. (m & -4) - 1, step 4
    xorl    %eax, %eax
.Lvec:
    cmpq    %r11, %rax
    jae     .Lreduce
    vmovupd (%rdx,%rax,8), %ymm4    # A[i][j..j+3]
    vmulpd  (%r9,%rax,8), %ymm4, %ymm5   # A * p[j..j+3]
    vaddpd  %ymm5, %ymm2, %ymm2          # dot += A*p
    vmulpd  %ymm3, %ymm4, %ymm5          # A * r[i]
    vmovupd (%rcx,%rax,8), %ymm4         # s[j..j+3]
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%rcx,%rax,8)         # s[j..j+3] += A*r[i]
    addq    $4, %rax
    jmp     .Lvec

.Lreduce:
    # reduce ymm2 to scalar in low lane of xmm2
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2          # [s0+s2, s1+s3]
    vhaddpd %xmm2, %xmm2, %xmm2          # [s0+s2+s1+s3, same]

    # scalar part: j = (m & -4) .. m-1
.Lscal:
    cmpq    %rdi, %rax
    jae     .Lrowdone
    vmovsd  (%rdx,%rax,8), %xmm4         # A[i][j]
    vmulsd  (%r9,%rax,8), %xmm4, %xmm5   # A*p[j]
    vaddsd  %xmm5, %xmm2, %xmm2          # sum += A*p
    vmulsd  %xmm3, %xmm4, %xmm5          # A*r[i]
    vmovsd  (%rcx,%rax,8), %xmm6         # s[j]
    vaddsd  %xmm5, %xmm6, %xmm6
    vmovsd  %xmm6, (%rcx,%rax,8)         # s[j] += A*r[i]
    incq    %rax
    jmp     .Lscal

.Lrowdone:
    vmovsd  %xmm2, (%r8)                 # q[i] = sum

    # advance pointers
    movq    %rdi, %rax
    shlq    $3, %rax                     # 8*m bytes per row of A
    addq    %rax, %rdx
    addq    $8, %r10                     # next r[i]
    addq    $8, %r8                      # next q[i]
    decq    %rsi
    jnz     .Lrow

    vzeroupper
    ret

    .size   bicg, . - bicg
