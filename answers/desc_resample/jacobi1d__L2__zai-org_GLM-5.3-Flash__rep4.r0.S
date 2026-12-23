# void jacobi1d(long tsteps, long n, double *A, double *B)
#
# Performs tsteps Jacobi iterations.  Each iteration consists of two
# "sweeps":
#   sweep 1: B[i] = (A[i-1] + A[i] + A[i+1]) * (1/3)   for 1 <= i <= n-2
#   sweep 2: A[i] = (B[i-1] + B[i] + B[i+1]) * (1/3)   for 1 <= i <= n-2
# Elements 0 and n-1 of both arrays are never written.
#
# Register usage:
#   rbx : remaining sweep counter (2 * tsteps)
#   r12 : cnt = n - 2  (number of interior elements)
#   r13 : current source pointer
#   r14 : current destination pointer
#   r15 : running source load pointer
#   rbp : sweep counter (same as rbx, duplicated here for clarity of layout)
#   rcx : running destination store pointer
#   rax : vector loop iteration count
#   rsi : scalar remainder count
#   ymm4: broadcast of 1.0/3.0

    .text
    .globl  jacobi1d
    .type   jacobi1d, @function
jacobi1d:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %rbx              # rbx = tsteps
    mov     %rsi, %r12              # r12 = n
    mov     %rdx, %r13              # r13 = A (first sweep: source)
    mov     %rcx, %r14              # r14 = B (first sweep: destination)

    vbroadcastsd inv3(%rip), %ymm4

    add     $-2, %r12               # r12 = cnt = n - 2 (interior count, >= 1)
    lea     (%rbx,%rbx), %rbp       # rbp = 2 * tsteps total sweeps

.Lpass:
    # --- one sweep: dst[i] = (src[i-1] + src[i] + src[i+1]) / 3 ---
    mov     %r13, %r15              # r15 = source base; first load reads src[i-1] = src[0]
    lea     8(%r14), %rcx           # rcx = destination element 1

    mov     %r12, %rax
    shr     $2, %rax                # number of full 4-element vector iterations
    test    %rax, %rax
    je      .Lscalar

.Lvec:
    # lanes:  [r15]=src[i-1+k], [r15+8]=src[i+k], [r15+16]=src[i+1+k]
    # sum lane k = dst[i+k]; store at (%rcx) which points at dst[i]
    vmovupd (%r15), %ymm0
    vmovupd 8(%r15), %ymm1
    vmovupd 16(%r15), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm4, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx)
    add     $32, %r15
    add     $32, %rcx
    dec     %rax
    jnz     .Lvec

.Lscalar:
    # handle the last (cnt & 3) interior elements scalarly
    mov     %r12, %rsi
    and     $3, %rsi
    jz      .Lsweepdone
.Lsloop:
    vmovsd  (%r15), %xmm0           # src[i-1]
    vmovsd  8(%r15), %xmm1          # src[i]
    vmovsd  16(%r15), %xmm2         # src[i+1]  (<= src[n-1], a read only)
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vmulsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx)           # dst[i]  (<= dst[n-2])
    add     $8, %r15
    add     $8, %rcx
    dec     %rsi
    jnz     .Lsloop

.Lsweepdone:
    # swap source and destination for the second sweep (and restore
    # the A->B orientation after every pair of sweeps)
    xchg    %r13, %r14
    dec     %rbp
    jnz     .Lpass

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .section .rodata
    .align 16
inv3:
    .double 0.3333333333333333      # nearest double to 1.0/3.0

    .size jacobi1d, .-jacobi1d
