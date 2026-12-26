# jacobi1d(tsteps, n, A, B)
# void jacobi1d(long tsteps, long n, double *A, double *B)
#
# for (t = 0; t < tsteps; t++) {
#     for (i = 1; i <= n-2; i++) B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0;
#     for (i = 1; i <= n-2; i++) A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0;
# }
#
# System V AMD64: rdi = tsteps, rsi = n, rdx = A, rcx = B
# Uses AVX2 for the main vector loop (4 doubles / iteration) and a
# scalar tail for the remaining 0..3 elements. No AVX-512.

    .text
    .globl  jacobi1d
    .type   jacobi1d, @function

# ---------------------------------------------------------------------------
# Macro: one full stencil pass (dst[i] = (src[i-1]+src[i]+src[i+1])/3.0,
#        i = 1 .. n-2).
#   \src : register holding source array base
#   \dst : register holding destination array base
#   \lbl : label prefix (must be unique per instantiation)
# Clobbers: rax, r8, r9, r10, r11, xmm0-2, ymm0-2 (uses ymm4 = 3.0)
# ---------------------------------------------------------------------------
.macro STENCIL src, dst, lbl
    lea     8(\src), %r8              # r8 = &src[1] (read  start at i-1 = 0)
    lea     8(\dst), %r9              # r9 = &dst[1] (write start at i   = 1)
    lea     -2(%rbx), %r10            # r10 = n - 2 (number of interior elems)

    # ---- vector loop: 4 elements per iteration ----
    mov     %r10, %rax
    shr     $2, %rax                  # rax = (n-2) / 4 full vectors
    je      \lbl\()_tail
    mov     %rax, %r11
\lbl\()_v:
    vmovups -8(%r8), %ymm0            # src[i-1 .. i+2]
    vmovups   (%r8), %ymm1            # src[i   .. i+3]
    vmovups  8(%r8), %ymm2            # src[i+1 .. i+4]
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vdivpd  %ymm4, %ymm0, %ymm0       # / 3.0
    vmovups %ymm0, (%r9)
    add     $32, %r8
    add     $32, %r9
    dec     %r11
    jne     \lbl\()_v

\lbl\()_tail:
    # ---- scalar tail: remaining (n-2) & 3 elements ----
    mov     %r10, %rax
    and     $3, %rax
    je      \lbl\()_done
\lbl\()_s:
    movsd   -8(%r8), %xmm0
    addsd    (%r8), %xmm0
    addsd   8(%r8), %xmm0
    divsd   %xmm4, %xmm0              # / 3.0
    movsd   %xmm0, (%r9)
    add     $8, %r8
    add     $8, %r9
    dec     %rax
    jne     \lbl\()_s
\lbl\()_done:
.endm

# ---------------------------------------------------------------------------
    .align 16
jacobi1d:
    push    %rbx                      # callee-saved regs we use
    push    %r12
    push    %r13
    push    %r14

    mov     %rsi, %rbx                # rbx = n
    mov     %rdi, %r12                # r12 = tsteps (loop counter)
    mov     %rdx, %r13                # r13 = A
    mov     %rcx, %r14                # r14 = B

    vbroadcastsd const3(%rip), %ymm4 # ymm4 = {3.0, 3.0, 3.0, 3.0}

.Ltime_step:
    # B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0   for i = 1 .. n-2
    STENCIL %r13, %r14, .Lfirst

    # A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0   for i = 1 .. n-2
    STENCIL %r14, %r13, .Lsecond

    dec     %r12
    jne     .Ltime_step

    vzeroupper
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size   jacobi1d, .-jacobi1d

# ---------------------------------------------------------------------------
    .section .rodata
    .align 8
const3:
    .double 3.0

    .section .note.GNU-stack,"",@progbits
