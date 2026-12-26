# =====================================================================
# heat3d(long tsteps, long n, double *A, double *B)   --  SysV x86-64
#
#   (i,j,k) element is at index (i*n + j)*n + k   (k fastest)
#   repeat tsteps times:
#       B[interior] <- stencil of A
#       A[interior] <- stencil of B        (boundaries never written)
#
# Vectorized over the fastest index (k) with AVX, 4 doubles per block,
# unrolled two blocks per iteration.  The scalar evaluation order of the
# C expression (sub, add, mul, then acc += term_i, + term_j, + term_k)
# is reproduced exactly, so results match the plain C code bit for bit.
# Tile remainders (up to 3 points) are computed with scalar instructions.
#
# FIX vs previous version: the 0.125 constant is now an explicitly
# declared 32-byte vector (four doubles) loaded with vmovupd.  The old
# "vmovddup m64 -> ymm" form does not exist as a ymm instruction; the
# assembler silently encoded a 256-bit load that read 24 bytes of
# unrelated rodata into lanes 1-3 of ymm15, corrupting all vector
# results (NaN for larger n).  Every lane of ymm15 is now a real 0.125.
# =====================================================================

    .text
    .globl heat3d
    .type  heat3d, @function

# ---------------------------------------------------------------------
# STENCIL IN, OUT
#   Out[i][j][k] <- stencil(IN) for interior points.
#   Register contract (set up by heat3d):
#     rbx  = n                rbp  = 8*n      (j stride, bytes)
#     r12  = 8*n*n            ymm15 = 0.125 (4 doubles)
#     (%rsp)= scratch counter slot
#   Row pointers used inside: r8=rC r9=rN r10=rS r11=rW rsi=rE rdi=rO
#   Clobbers rax rcx rdx rsi rdi r8-r11 ymm0-7 (all caller-saved).
# ---------------------------------------------------------------------
    .macro STENCIL IN, OUT
    movq  $1, (%rsp)                 # i = 1
.Li\@:
    mov   (%rsp), %rdx               # rdx = i
    imul  %r12, %rdx                 # rdx = i * 8n^2
    lea   (\IN,%rdx), %r8            # r8  = &IN[i][0][0]
    lea   (\OUT,%rdx), %rdi          # rdi = &OUT[i][0][0]
    add   %rbp, %r8                  # rC -> &IN[i][1][0]
    add   %rbp, %rdi                 # rO -> &OUT[i][1][0]
    mov   %r8, %r9
    sub   %r12, %r9                  # rN -> &IN[i-1][1][0]
    lea   (%r8,%r12), %r10           # rS -> &IN[i+1][1][0]
    mov   %r8, %r11
    sub   %rbp, %r11                 # rW -> &IN[i][0][0]
    lea   (%r8,%rbp), %rsi           # rE -> &IN[i][2][0]
    lea   -2(%rbx), %rcx             # rcx = n-2 rows
    .p2align 4
.Lj\@:
    mov   $8, %rax                   # rax = 8*k    (k = 1)
    lea   -72(%rbp), %rdx            # pair limit   8*(n-9)  (may be < 0)
    cmp   %rdx, %rax
    jg    .Lone\@
    .p2align 4
.Lkv2\@:
    # ---------------- block A : k0 .. k0+3 ----------------
    vmovupd (%r8,%rax), %ymm0        # C
    vaddpd  %ymm0, %ymm0, %ymm1      # 2C
    vmovupd (%r10,%rax), %ymm2       # IN[i+1][j][..]
    vmovupd (%r9,%rax),  %ymm3       # IN[i-1][j][..]
    vsubpd  %ymm1, %ymm2, %ymm2      # ip - 2C
    vaddpd  %ymm3, %ymm2, %ymm2      #    + im
    vmulpd  %ymm15, %ymm2, %ymm2     #    * 0.125
    vaddpd  %ymm2, %ymm0, %ymm0      # acc = C + term_i
    vmovupd (%rsi,%rax), %ymm2       # IN[i][j+1][..]
    vmovupd (%r11,%rax), %ymm3       # IN[i][j-1][..]
    vsubpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm3, %ymm2, %ymm2
    vmulpd  %ymm15, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0      # acc += term_j
    vmovupd 8(%r8,%rax),  %ymm2      # IN[i][j][k+1..k+4]
    vmovupd -8(%r8,%rax), %ymm3      # IN[i][j][k-1..k+2]
    vsubpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm3, %ymm2, %ymm2
    vmulpd  %ymm15, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0      # acc += term_k
    vmovupd %ymm0, (%rdi,%rax)
    # ---------------- block B : k0+4 .. k0+7 ----------------
    vmovupd 32(%r8,%rax), %ymm4
    vaddpd  %ymm4, %ymm4, %ymm5
    vmovupd 32(%r10,%rax), %ymm6
    vmovupd 32(%r9,%rax),  %ymm7
    vsubpd  %ymm5, %ymm6, %ymm6
    vaddpd  %ymm7, %ymm6, %ymm6
    vmulpd  %ymm15, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm4, %ymm4
    vmovupd 32(%rsi,%rax), %ymm6
    vmovupd 32(%r11,%rax), %ymm7
    vsubpd  %ymm5, %ymm6, %ymm6
    vaddpd  %ymm7, %ymm6, %ymm6
    vmulpd  %ymm15, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm4, %ymm4
    vmovupd 40(%r8,%rax),  %ymm6
    vmovupd 24(%r8,%rax),  %ymm7
    vsubpd  %ymm5, %ymm6, %ymm6
    vaddpd  %ymm7, %ymm6, %ymm6
    vmulpd  %ymm15, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm4, %ymm4
    vmovupd %ymm4, 32(%rdi,%rax)
    add   $64, %rax
    cmp   %rdx, %rax
    jle   .Lkv2\@
.Lone\@:
    lea   -40(%rbp), %rdx            # single-block limit 8*(n-5)
    cmp   %rdx, %rax
    jg    .Ltail\@
.Lkv1\@:
    vmovupd (%r8,%rax), %ymm0
    vaddpd  %ymm0, %ymm0, %ymm1
    vmovupd (%r10,%rax), %ymm2
    vmovupd (%r9,%rax),  %ymm3
    vsubpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm3, %ymm2, %ymm2
    vmulpd  %ymm15, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovupd (%rsi,%rax), %ymm2
    vmovupd (%r11,%rax), %ymm3
    vsubpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm3, %ymm2, %ymm2
    vmulpd  %ymm15, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovupd 8(%r8,%rax),  %ymm2
    vmovupd -8(%r8,%rax), %ymm3
    vsubpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm3, %ymm2, %ymm2
    vmulpd  %ymm15, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi,%rax)
    add   $32, %rax
    cmp   %rdx, %rax
    jle   .Lkv1\@
.Ltail\@:
    lea   -16(%rbp), %rdx            # scalar limit 8*(n-2)
    cmp   %rdx, %rax
    jg    .Lrow\@
.Lkt\@:
    vmovsd (%r8,%rax), %xmm0         # C
    vaddsd %xmm0, %xmm0, %xmm1       # 2C
    vmovsd (%r10,%rax), %xmm2        # IN[i+1]
    vsubsd %xmm1, %xmm2, %xmm2
    vaddsd (%r9,%rax), %xmm2, %xmm2  # + IN[i-1]
    vmulsd %xmm15, %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    vmovsd (%rsi,%rax), %xmm2        # IN[j+1]
    vsubsd %xmm1, %xmm2, %xmm2
    vaddsd (%r11,%rax), %xmm2, %xmm2 # + IN[j-1]
    vmulsd %xmm15, %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    vmovsd 8(%r8,%rax), %xmm2        # IN[k+1]
    vsubsd %xmm1, %xmm2, %xmm2
    vaddsd -8(%r8,%rax), %xmm2, %xmm2 # + IN[k-1]
    vmulsd %xmm15, %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    vmovsd %xmm0, (%rdi,%rax)
    add   $8, %rax
    cmp   %rdx, %rax
    jle   .Lkt\@
.Lrow\@:
    add   %rbp, %r8                  # all six row pointers -> j+1
    add   %rbp, %r9
    add   %rbp, %r10
    add   %rbp, %r11
    add   %rbp, %rsi
    add   %rbp, %rdi
    dec   %rcx
    jne   .Lj\@
    incq  (%rsp)                     # i += 1
    mov   (%rsp), %rdx
    lea   -1(%rbx), %rcx             # rcx = n-1
    cmp   %rcx, %rdx
    jl    .Li\@                      # while i < n-1
    .endm

# =====================================================================
heat3d:
    push  %rbp
    push  %rbx
    push  %r12
    push  %r13
    push  %r14
    push  %r15
    sub   $8, %rsp                   # aligned frame; (%rsp) = i counter slot

    mov   %rsi, %rbx                 # n
    mov   %rdi, %r15                 # tsteps
    mov   %rdx, %r13                 # A
    mov   %rcx, %r14                 # B
    mov   %rbx, %rbp
    shl   $3, %rbp                   # rbp = 8n
    mov   %rbx, %r12
    imul  %rbp, %r12                 # r12 = 8n^2
    vmovupd .LCV(%rip), %ymm15       # ymm15 = 4 x 0.125  (32 declared bytes)

    .p2align 4
.Lstep:
    STENCIL %r13, %r14               # B[interior] <- stencil(A)
    STENCIL %r14, %r13               # A[interior] <- stencil(B)
    dec   %r15
    jne   .Lstep

    vzeroupper
    add   $8, %rsp
    pop   %r15
    pop   %r14
    pop   %r13
    pop   %r12
    pop   %rbx
    pop   %rbp
    ret

    .size heat3d, .-heat3d

    .section .rodata
    .p2align 4
.LCV:
    .double 0.125, 0.125, 0.125, 0.125

    .section .note.GNU-stack,"",@progbits
