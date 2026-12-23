# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# Computes s = A^T r  (m elements) and q = A p  (n elements),
# where A is an n x m row-major matrix.
#
# System V AMD64 args: rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, stack: r

    .text
    .globl bicg
    .type bicg, @function
bicg:
    push %rbx

    mov %rsi, %rbx              # rbx = n (row counter)
    mov 16(%rsp), %r10          # r10 = r (7th argument, on the stack)

    # s[0..m-1] = 0  (s is output-only, so we must initialize it)
    vxorpd %xmm0, %xmm0, %xmm0
    mov %rcx, %r11
    mov %rdi, %rax
.Lzero_s:
    test %rax, %rax
    jz .Lzero_done
    vmovsd %xmm0, (%r11)
    add $8, %r11
    dec %rax
    jnz .Lzero_s
.Lzero_done:

.Lrow_loop:
    ################################################################
    # q[i] = sum_j A[i][j] * p[j]   (dot product of row i with p)
    ################################################################
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3
    mov %rdx, %rsi              # rsi = current A row pointer
    mov %r9, %r11               # r11 = p pointer
    mov %rdi, %rax              # rax = k = m
.Ldot16:
    cmp $16, %rax
    jb .Ldot4
    vmovupd (%rsi), %ymm4
    vmulpd (%r11), %ymm4, %ymm4
    vaddpd %ymm4, %ymm0, %ymm0
    vmovupd 32(%rsi), %ymm4
    vmulpd 32(%r11), %ymm4, %ymm4
    vaddpd %ymm4, %ymm1, %ymm1
    vmovupd 64(%rsi), %ymm4
    vmulpd 64(%r11), %ymm4, %ymm4
    vaddpd %ymm4, %ymm2, %ymm2
    vmovupd 96(%rsi), %ymm4
    vmulpd 96(%r11), %ymm4, %ymm4
    vaddpd %ymm4, %ymm3, %ymm3
    add $128, %rsi
    add $128, %r11
    sub $16, %rax
    jmp .Ldot16
.Ldot4:
    cmp $4, %rax
    jb .Ldot_scalar
    vmovupd (%rsi), %ymm4
    vmulpd (%r11), %ymm4, %ymm4
    vaddpd %ymm4, %ymm0, %ymm0
    add $32, %rsi
    add $32, %r11
    sub $4, %rax
    jmp .Ldot4
.Ldot_scalar:
    vxorpd %xmm5, %xmm5, %xmm5
    test %rax, %rax
    jz .Ldot_hsum
.Ldot_s1:
    vmovsd (%rsi), %xmm4
    vmulsd (%r11), %xmm4, %xmm4
    vaddsd %xmm4, %xmm5, %xmm5
    add $8, %rsi
    add $8, %r11
    dec %rax
    jnz .Ldot_s1
.Ldot_hsum:
    # horizontal reduction of the four accumulators
    vextractf128 $1, %ymm0, %xmm4
    vaddpd %xmm4, %xmm0, %xmm0
    vextractf128 $1, %ymm1, %xmm4
    vaddpd %xmm4, %xmm1, %xmm1
    vextractf128 $1, %ymm2, %xmm4
    vaddpd %xmm4, %xmm2, %xmm2
    vextractf128 $1, %ymm3, %xmm4
    vaddpd %xmm4, %xmm3, %xmm3
    vaddpd %xmm2, %xmm0, %xmm0
    vaddpd %xmm3, %xmm1, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    # add the scalar-remainder sum
    vaddsd %xmm5, %xmm0, %xmm0
    vmovsd %xmm0, (%r8)         # q[i] = result

    ################################################################
    # s[j] += r[i] * A[i][j]   (axpy of row i scaled by r[i] into s)
    ################################################################
    vbroadcastsd (%r10), %ymm5  # ymm5 = r[i] broadcast
    mov %rdx, %rsi              # rsi = current A row pointer
    mov %rcx, %r11              # r11 = s pointer
    mov %rdi, %rax              # rax = k = m
.Lup16:
    cmp $16, %rax
    jb .Lup4
    vmovupd (%rsi), %ymm6
    vmulpd %ymm5, %ymm6, %ymm6
    vmovupd 32(%rsi), %ymm7
    vmulpd %ymm5, %ymm7, %ymm7
    vmovupd (%r11), %ymm8
    vaddpd %ymm6, %ymm8, %ymm8
    vmovupd %ymm8, (%r11)
    vmovupd 32(%r11), %ymm8
    vaddpd %ymm7, %ymm8, %ymm8
    vmovupd %ymm8, 32(%r11)
    vmovupd 64(%rsi), %ymm6
    vmulpd %ymm5, %ymm6, %ymm6
    vmovupd 96(%rsi), %ymm7
    vmulpd %ymm5, %ymm7, %ymm7
    vmovupd 64(%r11), %ymm8
    vaddpd %ymm6, %ymm8, %ymm8
    vmovupd %ymm8, 64(%r11)
    vmovupd 96(%r11), %ymm8
    vaddpd %ymm7, %ymm8, %ymm8
    vmovupd %ymm8, 96(%r11)
    add $128, %rsi
    add $128, %r11
    sub $16, %rax
    jmp .Lup16
.Lup4:
    cmp $4, %rax
    jb .Lup_scalar
    vmovupd (%rsi), %ymm6
    vmulpd %ymm5, %ymm6, %ymm6
    vmovupd (%r11), %ymm8
    vaddpd %ymm6, %ymm8, %ymm8
    vmovupd %ymm8, (%r11)
    add $32, %rsi
    add $32, %r11
    sub $4, %rax
    jmp .Lup4
.Lup_scalar:
    test %rax, %rax
    jz .Lrow_next
.Lup_s1:
    vmovsd (%rsi), %xmm6
    vmulsd %xmm5, %xmm6, %xmm6
    vaddsd (%r11), %xmm6, %xmm6
    vmovsd %xmm6, (%r11)
    add $8, %rsi
    add $8, %r11
    dec %rax
    jnz .Lup_s1

.Lrow_next:
    lea (%rdx,%rdi,8), %rdx     # A += m (next row)
    lea (%rcx,%rdi,8), %rcx     # s += m (next row block)
    add $8, %r10                # r++
    add $8, %r8                 # q++
    dec %rbx
    jnz .Lrow_loop

    pop %rbx
    ret
.Lend_bicg:
    .size bicg, .Lend_bicg-bicg
