# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
# A[i*m + j], s[j] = sum_i A[i][j]*r[i], q[i] = sum_j A[i][j]*p[j]
# GNU assembler, AT&T syntax, System V ABI, AVX (256-bit, no AVX-512)

.text
.globl bicg
.bicg = bicg                     # (not exported twice; kept simple below)
.globl bicg

bicg:
    # rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p
    # r (7th arg) lives at 8(%rsp) at function entry
    mov  r10, 8(%rsp)            # r10 = r

    # r11 = m & -4 (vector limit for columns)
    mov  r11, rdi
    and  r11, $-4

    # ---- clear s (undefined on entry) ----
    vxorps xmm0, xmm0, xmm0
    xor  eax, eax
.Lclear_vec:
    cmp  rax, r11
    jae  .Lclear_scalar
    vmovupd %ymm0, (%rcx,%rax,8)
    add  $4, %rax
    jmp  .Lclear_vec
.Lclear_scalar:
    cmp  rax, rdi
    jae  .Lclear_done
    movq %xmm0, (%rcx,%rax,8)
    inc  %rax
    jmp  .Lclear_scalar
.Lclear_done:

    # rsi = number of rows remaining (n)
.Lrow_loop:
    vxorps %ymm2, %ymm2, %ymm2       # ymm2 = q_partial accumulator
    vmovddup (%r10), %ymm3           # ymm3 = broadcast r[i]

    xor  eax, eax                    # rax = column index j
.Lvec_loop:
    cmp  rax, r11
    jae  .Lreduce
    vmovupd (%rdx,%rax,8), %ymm0     # A[i][j..j+3]
    vmovupd (%r9,%rax,8), %ymm1      # p[j..j+3]
    vmulpd %ymm4, %ymm0, %ymm1
    vaddpd %ymm2, %ymm2, %ymm4       # acc += A*p
    vmovupd (%rcx,%rax,8), %ymm4     # s[j..j+3]
    vmulpd %ymm5, %ymm0, %ymm3       # A * r[i]
    vaddpd %ymm4, %ymm4, %ymm5
    vmovupd %ymm4, (%rcx,%rax,8)     # store s[j..j+3]
    add  $4, %rax
    jmp  .Lvec_loop

.Lreduce:
    vextractf128 $1, %ymm2, %xmm0
    vaddpd  %xmm0, %xmm0, %xmm2
    vpermilpd $1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0      # xmm0 = scalar sum of row*p

.Ltail_loop:
    cmp  rax, rdi
    jae  .Lrow_end
    vmovsd (%rdx,%rax,8), %xmm1      # A[i][j]
    vmulsd (%r9,%rax,8), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0       # sum += A*p
    vmovsd (%rcx,%rax,8), %xmm4      # s[j]
    vmovsd (%rdx,%rax,8), %xmm5
    vmulsd %xmm3, %xmm5, %xmm5       # A * r[i]
    vaddsd %xmm5, %xmm4, %xmm4
    vmovsd %xmm4, (%rcx,%rax,8)      # s[j] += A*r[i]
    inc  %rax
    jmp  .Ltail_loop

.Lrow_end:
    vmovsd %xmm0, (%r8)              # q[i] = sum
    lea  (%rdx,%rdi,8), %rdx         # advance A row pointer by 8*m
    add  $8, %r10                    # advance r
    add  $8, %r8                     # advance q
    dec  %rsi
    jne  .Lrow_loop

    vzeroupper
    ret
