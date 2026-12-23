# void gesummv(long n, double alpha, double beta, const double *A,
#              const double *B, double *tmp, const double *x, double *y)
#
# Computes: y[i] = alpha * tmp[i] + beta * (B[i][:] . x),
# where tmp[i] = A[i][:] . x  (tmp used as scratch, as permitted).
#
# Uses AVX (256-bit) for the dot products with an 8x unrolled main loop,
# a 4-wide tail block, and a scalar loop for the final 0-3 elements.
# No FMA is used (plain mul + add), only AVX/AVX2-era VEX instructions.

    .text
    .globl  gesummv
    .type   gesummv, @function

# ---- Register assignment (System V ABI) ----
# IN : rdi = n, xmm0 = alpha, xmm1 = beta, rsi = A, rdx = B,
#      rcx = tmp, r8 = x, r9 = y
# USED:
#   rbx  = n preserved across both phases
#   r12  = x base pointer
#   r13  = tmp base pointer
#   rdi  = row stride in bytes (n*8)
#   r11  = tmp end pointer (loop bound)
#   rsi  = roving A row pointer (phase 1)
#   rdx  = roving B row pointer (phase 2)
#   rcx  = roving tmp pointer
#   r9   = roving y pointer (phase 2)
#   r10  = roving x pointer within a row
#   rax  = remaining element counter within a row
#   xmm15 = alpha, xmm14 = beta
#   ymm0/ymm1 : two vector accumulators, xmm2 : scalar tail accumulator

gesummv:
    push    %rbx
    push    %r12
    push    %r13
                                # (3 pushes: stack stays 16-byte aligned)

    mov     %rdi, %rbx          # rbx = n
    mov     %r8,  %r12          # r12 = x base
    mov     %rcx, %r13          # r13 = tmp base
    vmovapd %xmm0, %xmm15       # xmm15 = alpha
    vmovapd %xmm1, %xmm14       # xmm14 = beta

    shl     $3, %rdi            # rdi = n * 8  (row stride in bytes)
    mov     %rcx, %r11
    add     %rdi, %r11          # r11 = tmp + n*8  (one-past-last of tmp)

# ================= Phase 1: tmp = A * x =================
.Lrow1:
    mov     %rbx, %rax          # rax = j = n (count remaining elements)
    mov     %r12, %r10          # r10 = x
    vxorpd  %ymm0, %ymm0, %ymm0 # accumulator A
    vxorpd  %ymm1, %ymm1, %ymm1 # accumulator B
    vxorpd  %xmm2, %xmm2, %xmm2 # scalar accumulator (tail)
    cmp     $8, %rax
    jb      .Ltail1

.Lvec1:                         # process 8 doubles: 2 x 4-wide FMA-less blocks
    vmovupd (%r10), %ymm3
    vmulpd  (%rsi), %ymm3, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    vmovupd 32(%r10), %ymm5
    vmulpd  32(%rsi), %ymm5, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1
    add     $64, %r10
    add     $64, %rsi
    sub     $8, %rax
    cmp     $8, %rax
    jae     .Lvec1

.Ltail1:
    cmp     $4, %rax
    jb      .Lrem1
    vmovupd (%r10), %ymm3       # one 4-wide block
    vmulpd  (%rsi), %ymm3, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    add     $32, %r10
    add     $32, %rsi
    sub     $4, %rax

.Lrem1:
    test    %rax, %rax
    jz      .Ldone1
.Lsc1:                          # scalar tail: 0..3 elements
    vmovsd  (%r10), %xmm3
    vmulsd  (%rsi), %xmm3, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2
    add     $8, %r10
    add     $8, %rsi
    dec     %rax
    jnz     .Lsc1

.Ldone1:
    vaddsd  %xmm2, %xmm0, %xmm0 # fold scalar tail into lane 0
    vextractf128 $1, %ymm0, %xmm3
    vaddpd  %xmm3, %xmm0, %xmm0 # horizontal reduce ymm0
    vextractf128 $1, %ymm1, %xmm3
    vaddpd  %xmm3, %xmm1, %xmm1 # horizontal reduce ymm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0 # xmm0 lane 0 = full dot product
    vmovsd  %xmm0, (%rcx)       # tmp[i] = dot(A row i, x)

    add     %rdi, %rsi          # next A row
    add     $8, %rcx            # next tmp element
    cmp     %r11, %rcx
    jne     .Lrow1

# ================= Phase 2: y = alpha*tmp + beta*(B*x) =================
    mov     %r13, %rcx          # restart tmp pointer

.Lrow2:
    mov     %rbx, %rax          # rax = j = n
    mov     %r12, %r10          # r10 = x
    vxorpd  %ymm0, %ymm0, %ymm0 # accumulator A
    vxorpd  %ymm1, %ymm1, %ymm1 # accumulator B
    vxorpd  %xmm2, %xmm2, %xmm2 # scalar accumulator (tail)
    cmp     $8, %rax
    jb      .Ltail2

.Lvec2:                         # process 8 doubles
    vmovupd (%r10), %ymm3
    vmulpd  (%rdx), %ymm3, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    vmovupd 32(%r10), %ymm5
    vmulpd  32(%rdx), %ymm5, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1
    add     $64, %r10
    add     $64, %rdx
    sub     $8, %rax
    cmp     $8, %rax
    jae     .Lvec2

.Ltail2:
    cmp     $4, %rax
    jb      .Lrem2
    vmovupd (%r10), %ymm3
    vmulpd  (%rdx), %ymm3, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    add     $32, %r10
    add     $32, %rdx
    sub     $4, %rax

.Lrem2:
    test    %rax, %rax
    jz      .Ldone2
.Lsc2:                          # scalar tail: 0..3 elements
    vmovsd  (%r10), %xmm3
    vmulsd  (%rdx), %xmm3, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2
    add     $8, %r10
    add     $8, %rdx
    dec     %rax
    jnz     .Lsc2

.Ldone2:
    vaddsd  %xmm2, %xmm0, %xmm0 # fold scalar tail into lane 0
    vextractf128 $1, %ymm0, %xmm3
    vaddpd  %xmm3, %xmm0, %xmm0 # horizontal reduce ymm0
    vextractf128 $1, %ymm1, %xmm3
    vaddpd  %xmm3, %xmm1, %xmm1 # horizontal reduce ymm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0 # xmm0 lane 0 = dot(B row i, x)

    vmovsd  (%rcx), %xmm5       # xmm5 = tmp[i] (= alpha's A-dot is applied here)
    vmulsd  %xmm15, %xmm5, %xmm5 # xmm5 = alpha * tmp[i]
    vmulsd  %xmm14, %xmm0, %xmm0 # xmm0 = beta * dot(B row i, x)
    vaddsd  %xmm0, %xmm5, %xmm5  # xmm5 = alpha*tmp[i] + beta*Bdot
    vmovsd  %xmm5, (%r9)         # y[i] = result

    add     %rdi, %rdx          # next B row
    add     $8, %r9             # next y element
    add     $8, %rcx            # next tmp element
    cmp     %r11, %rcx
    jne     .Lrow2

    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size   gesummv, .-gesummv

    # If a non-executable stack is desired:
    .section .note.GNU-stack,"",@progbits
