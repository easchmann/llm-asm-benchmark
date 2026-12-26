# void bicg(long m, long n, const double *A, double *s, double *q,
#            const double *p, const double *r)
#
# for (long i = 0; i < m; i++) s[i] = 0.0;
# for (long i = 0; i < n; i++) {
#     q[i] = 0.0;
#     for (long j = 0; j < m; j++) {
#         s[j] = s[j] + r[i] * A[i*m + j];
#         q[i] = q[i] + A[i*m + j] * p[j];
#     }
# }
#
# The q[] reduction is accumulated strictly sequentially (j = 0,1,2,...)
# to match the reference operation order bit-for-bit; widening adds are
# avoided. The s[] update is vectorized across j, which preserves the
# exact per-element operation sequence (multiply, then add, no FMA).

.text
.globl bicg
.type bicg, @function
bicg:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    # 7th argument (r) is on the stack: 6 pushed regs (48) + return addr (8)
    mov  56(%rsp), %rbp          # %rbp = r

    mov  %rdi, %r15              # %r15 = m
    shl  $3, %r15                # %r15 = m * 8 (bytes per matrix row)
    xor  %ebx, %ebx              # i = 0

    # ------------------------------------------------------------------
    # Zero s[0..m-1]
    # ------------------------------------------------------------------
    mov  %rdi, %r10              # remaining count
    mov  %rcx, %r12              # %r12 -> s (running pointer)
    vxorpd %ymm6, %ymm6, %ymm6
.Lzero_vec:
    cmp  $4, %r10
    jl   .Lzero_tail
    vmovupd %ymm6, (%r12)
    add  $32, %r12
    sub  $4, %r10
    jmp  .Lzero_vec
.Lzero_tail:
    test %r10, %r10
    je   .Lzero_done
    vmovsd %xmm6, (%r12)
    add  $8, %r12
    dec  %r10
    jmp  .Lzero_tail
.Lzero_done:

    # ------------------------------------------------------------------
    # Main loop over i
    # ------------------------------------------------------------------
.Li_loop:
    cmp  %rsi, %rbx
    jge  .Ldone

    # r_i broadcast into %ymm13
    vmovsd (%rbp,%rbx,8), %xmm1
    vbroadcastsd %xmm1, %ymm13

    # q accumulator = 0.0
    vxorpd %xmm0, %xmm0, %xmm0

    # %r13 = A + i*m (start of row i)
    mov  %rbx, %rax
    imul %r15, %rax              # i * m * 8 bytes
    lea  (%rdx,%rax), %r13

    mov  %rcx, %r12              # %r12 -> s + 0
    mov  %r9,  %r14              # %r14 -> p + 0
    mov  %rdi, %r10              # j counter = m

.Lj_vec:
    cmp  $4, %r10
    jl   .Lj_tail

    # t = A[i*m + j .. j+3]
    vmovupd (%r13), %ymm1
    # s[j..j+3] += r_i * t
    vmulpd %ymm13, %ymm1, %ymm2
    vaddpd (%r12), %ymm2, %ymm2
    vmovupd %ymm2, (%r12)
    # u = t * p[j..j+3]
    vmulpd (%r14), %ymm1, %ymm2
    # q += u[0]; q += u[1]; q += u[2]; q += u[3]   (strict j order)
    vextractf128 $0, %ymm2, %xmm3
    vaddsd %xmm3, %xmm0, %xmm0
    vunpckhpd %xmm3, %xmm3, %xmm3
    vaddsd %xmm3, %xmm0, %xmm0
    vextractf128 $1, %ymm2, %xmm3
    vaddsd %xmm3, %xmm0, %xmm0
    vunpckhpd %xmm3, %xmm3, %xmm3
    vaddsd %xmm3, %xmm0, %xmm0

    add  $32, %r12
    add  $32, %r13
    add  $32, %r14
    sub  $4, %r10
    jmp  .Lj_vec

.Lj_tail:
    test %r10, %r10
    je   .Lj_done

    # a = A[i*m + j]
    vmovsd (%r13), %xmm1
    # s[j] = s[j] + r_i * a
    vmulsd %xmm13, %xmm1, %xmm3
    vaddsd (%r12), %xmm3, %xmm3
    vmovsd %xmm3, (%r12)
    # q = q + a * p[j]
    vmulsd (%r14), %xmm1, %xmm3
    vaddsd %xmm3, %xmm0, %xmm0

    add  $8, %r12
    add  $8, %r13
    add  $8, %r14
    dec  %r10
    jmp  .Lj_tail

.Lj_done:
    vmovsd %xmm0, (%r8,%rbx,8)   # q[i] = accumulator

    inc  %rbx
    jmp  .Li_loop

.Ldone:
    vzeroupper
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret
.size bicg, .-bicg
