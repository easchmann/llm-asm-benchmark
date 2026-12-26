    .text
    .globl  atax
    .type   atax, @function

# void atax(long m, long n, const double *A, const double *x,
#           double *y, double *tmp)
#   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
#
# Repurposed/working registers:
#   rdx = pointer to current row of A (advanced by 8*n per outer iter)
#   rax = i (outer loop counter)
#   r10 = byte offset along a row
#   r11 = zero (for integer zero stores)
#   rbp = NB  = 8*n        (full row length in bytes)
#   rbx = NB4 = NB & -32   (4-wide vector region length in bytes)

atax:
    push    %rbx
    push    %rbp

    lea     (,%rsi,8), %rbp         # NB = 8*n
    mov     %rbp, %rbx
    and     $-32, %rbx              # NB4 = NB & ~31
    xor     %r11d, %r11d            # zero

    # ---- Phase 1: y[j] = 0.0 for j = 0..n-1 ----
    vxorpd  %ymm0, %ymm0, %ymm0
    xor     %r10d, %r10d
.Lzy_vec:
    cmp     %rbx, %r10
    jae     .Lzy_tail
    vmovupd %ymm0, (%r8,%r10)
    add     $32, %r10
    jmp     .Lzy_vec
.Lzy_tail:
    cmp     %rbp, %r10
    jae     .Lzy_done
    mov     %r11, (%r8,%r10)        # bit pattern of +0.0
    add     $8, %r10
    jmp     .Lzy_tail
.Lzy_done:

    # ---- Phase 2: outer loop over rows i ----
    xor     %eax, %eax              # i = 0
.Louter:
    cmp     %rdi, %rax
    jae     .Ldone

    # ---- tmp[i] = dot(A row i, x) ----
    vxorpd  %ymm1, %ymm1, %ymm1     # vector accumulator
    xor     %r10d, %r10d
.Ldot_vec:
    cmp     %rbx, %r10
    jae     .Ldot_hsum
    vmovupd (%rdx,%r10), %ymm2      # A[i*n+j..j+3]
    vmulpd  (%rcx,%r10), %ymm2, %ymm2   # * x[j..j+3]
    vaddpd  %ymm2, %ymm1, %ymm1
    add     $32, %r10
    jmp     .Ldot_vec
.Ldot_hsum:
    vextractf128 $1, %ymm1, %xmm2   # fold 256 -> 128
    vaddpd  %xmm2, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm2   # fold 128 -> scalar
    vaddsd  %xmm2, %xmm1, %xmm1     # low double of xmm1 = partial sum
.Ldot_tail:
    cmp     %rbp, %r10
    jae     .Ldot_done
    vmovsd  (%rdx,%r10), %xmm2
    vmulsd  (%rcx,%r10), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    add     $8, %r10
    jmp     .Ldot_tail
.Ldot_done:
    vmovsd  %xmm1, (%r9,%rax,8)     # tmp[i] = result
    vpbroadcastq %xmm1, %ymm3       # all 4 lanes = tmp[i]

    # ---- y[j] += A[i*n+j] * tmp[i] ----
    xor     %r10d, %r10d
.Lupd_vec:
    cmp     %rbx, %r10
    jae     .Lupd_tail
    vmovupd (%rdx,%r10), %ymm2
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  (%r8,%r10), %ymm2, %ymm2
    vmovupd %ymm2, (%r8,%r10)
    add     $32, %r10
    jmp     .Lupd_vec
.Lupd_tail:
    cmp     %rbp, %r10
    jae     .Lupd_done
    vmovsd  (%rdx,%r10), %xmm2
    vmulsd  %xmm3, %xmm2, %xmm2     # low lane of xmm3 = tmp[i]
    vaddsd  (%r8,%r10), %xmm2, %xmm2
    vmovsd  %xmm2, (%r8,%r10)
    add     $8, %r10
    jmp     .Lupd_tail
.Lupd_done:

    lea     (%rdx,%rsi,8), %rdx     # advance to next row of A
    inc     %rax
    jmp     .Louter

.Ldone:
    vzeroupper
    pop     %rbp
    pop     %rbx
    ret
    .size   atax, .-atax

    .section .note.GNU-stack,"",@progbits
