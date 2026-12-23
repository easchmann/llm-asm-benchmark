/*  bicg.S  --  AVX2 implementation of the BiCG kernel
 *
 *  void bicg(long m, long n, const double *A, double *s, double *q,
 *            const double *p, const double *r);
 *
 *  Matrix A is n x m (row-major).  s,p length m;  q,r length n.
 *  No aliasing, m,n >= 1.
 */

.text
.global bicg
.type   bicg, @function
bicg:
    /* ---------- prologue ---------- */
    mov     8(%rsp), %r10          # load r (7th argument) before stack push
    push    %rbx                   # save callee-saved RBX (row pointer)
    push    %r13                   # save callee-saved R13 (loop bound)

    /* ---------- register setup ---------- */
    mov     %rdx, %rbx             # RBX = base address of A (current row)
    mov     %rdi, %rdx             # RDX = m
    shl     $3, %rdx               # RDX = m8 = m * 8  (row stride in bytes)
    # RDI = m  (inner loop bound)
    # RSI = n  (outer loop bound)
    # RCX = s  (output vector, length m)
    # R8  = q  (output vector, length n)
    # R9  = p  (input  vector, length m)
    # R10 = r  (input  vector, length n)
    xor     %r11, %r11             # R11 = i = 0  (outer loop counter)

    vxorpd  %ymm0, %ymm0, %ymm0    # YMM0 = 0.0 (4 doubles)

    /* ---------- initialize s[0..m-1] = 0 ---------- */
    xor     %rax, %rax             # j = 0
    mov     %rdi, %r13
    sub     $4, %r13               # R13 = m - 4
    jl      .Linit_scalar          # if m < 4, skip vector stores
.Linit_vec:
    vmovupd %ymm0, (%rcx,%rax,8)   # store 4 zeros
    add     $4, %rax
    cmp     %rax, %r13
    jge     .Linit_vec             # while j <= m-4
.Linit_scalar:
    cmp     %rdi, %rax
    jge     .Linit_done            # if j >= m, done
    vmovsd  %xmm0, (%rcx,%rax,8)   # scalar remainder store
    inc     %rax
    jmp     .Linit_scalar
.Linit_done:

    /* ---------- outer loop over i = 0 .. n-1 ---------- */
.Louter_loop:
    cmp     %rsi, %r11
    jge     .Lend_outer            # if i >= n, exit

    vxorpd  %ymm2, %ymm2, %ymm2    # YMM2 = vector accumulator for q[i]
    vxorpd  %xmm6, %xmm6, %xmm6    # XMM6 = scalar accumulator for q[i] remainder

    vbroadcastsd (%r10,%r11,8), %ymm1   # YMM1 = r[i] replicated 4x

    /* ---------- inner loop over j = 0 .. m-1 ---------- */
    xor     %rax, %rax             # j = 0
    mov     %rdi, %r13
    sub     $4, %r13               # R13 = m - 4
    jl      .Linner_scalar         # if m < 4, skip vector loop

.Linner_vec_loop:
    vmovupd (%rbx,%rax,8), %ymm3   # YMM3 = A[i*m + j .. j+3]
    vmovupd (%r9,%rax,8),  %ymm4   # YMM4 = p[j .. j+3]

    vmulpd  %ymm4, %ymm3, %ymm5    # YMM5 = A * p
    vaddpd  %ymm5, %ymm2, %ymm2    # q_vec += A * p

    vmovupd (%rcx,%rax,8), %ymm5   # YMM5 = s[j .. j+3]
    vmulpd  %ymm1, %ymm3, %ymm3    # YMM3 = A * r[i]  (reuse YMM3)
    vaddpd  %ymm3, %ymm5, %ymm5    # s += r[i] * A
    vmovupd %ymm5, (%rcx,%rax,8)   # store updated s

    add     $4, %rax
    cmp     %rax, %r13
    jge     .Linner_vec_loop       # while j <= m-4

.Linner_scalar:
    cmp     %rdi, %rax
    jge     .Linner_done           # if j >= m, done

    /* scalar iteration for remaining 1..3 elements */
    movsd   (%rbx,%rax,8), %xmm3   # XMM3 = A_ij
    movapd  %xmm3, %xmm7           # XMM7 = copy of A_ij
    movsd   (%r9,%rax,8),  %xmm4   # XMM4 = p_j
    mulsd   %xmm4, %xmm3           # XMM3 = A_ij * p_j
    addsd   %xmm3, %xmm6           # scalar q accumulator
    movsd   (%rcx,%rax,8), %xmm5   # XMM5 = s_j
    mulsd   (%r10,%r11,8), %xmm7   # XMM7 = r_i * A_ij
    addsd   %xmm7, %xmm5           # s_j += r_i * A_ij
    movsd   %xmm5, (%rcx,%rax,8)   # store s_j

    inc     %rax
    jmp     .Linner_scalar

.Linner_done:
    /* ---------- horizontal reduction of YMM2 -> q[i] ---------- */
    vextractf128 $1, %ymm2, %xmm3     # high 128 bits -> XMM3
    vaddpd  %xmm3, %xmm2, %xmm2       # XMM2 = low + high  (2 partial sums)
    vhaddpd %xmm2, %xmm2, %xmm2       # XMM2 = [sum, sum]
    addsd   %xmm6, %xmm2              # add scalar remainder
    movsd   %xmm2, (%r8,%r11,8)       # store q[i]

    /* ---------- advance to next row ---------- */
    add     %rdx, %rbx                # RBX += m8 (next row of A)
    inc     %r11
    jmp     .Louter_loop

.Lend_outer:
    pop     %r13
    pop     %rbx
    ret

.size   bicg, .-bicg
