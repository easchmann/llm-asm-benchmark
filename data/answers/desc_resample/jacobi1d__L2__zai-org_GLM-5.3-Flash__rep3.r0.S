# jacobi1d — 3-point Jacobi stencil, two half-steps per time step:
#   B_i = (A_{i-1} + A_i + A_{i+1}) / 3     for 1 <= i <= n-2
#   A_i = (B_{i-1} + B_i + B_{i+1}) / 3     for 1 <= i <= n-2
# Boundaries (index 0 and n-1) of both arrays are never written.
#
# GNU assembler, AT&T syntax, x86-64 System V.
# Uses AVX (-available on any AVX/AVX2 machine); no AVX-512.

    .text
    .globl  jacobi1d
    .type   jacobi1d, @function
    .p2align 4

# ---------------------------------------------------------------
# Macro PASS sreg, dreg :
#   dreg[1 .. n-2] = (sreg[i-1] + sreg[i] + sreg[i+1]) / 3
# Uses: %rax (src ptr), %rdx (dst ptr), %rsi, %rdi, %ymm0-2, %ymm15 (=3.0)
# ---------------------------------------------------------------
.macro PASS sreg, dreg
    mov     %r15, %rsi          # rsi = n
    sub     $2, %rsi            # m = n-2 interior elements
    mov     %rsi, %rdi
    and     $-4, %rdi           # rdi = number of elements handled by SIMD (multiple of 4)
    and     $3, %rsi            # rsi = scalar remainder count
    lea     8(\sreg), %rax      # rax -> &sreg[1]
    lea     8(\dreg), %rdx      # rdx -> &dreg[1]
    test    %rdi, %rdi
    jz      2f                  # no full 4-wide blocks

    .p2align 5
1:  vmovupd -8(%rax), %ymm0     # sreg[i-1 .. i+2]
    vmovupd  (%rax), %ymm1      # sreg[i   .. i+3]
    vmovupd  8(%rax), %ymm2     # sreg[i+1 .. i+4]
    vaddpd   %ymm1, %ymm0, %ymm0
    vaddpd   %ymm2, %ymm0, %ymm0
    vdivpd   %ymm15, %ymm0, %ymm0
    vmovupd  %ymm0, (%rdx)
    add     $32, %rax
    add     $32, %rdx
    sub     $4, %rdi
    jnz     1b

2:  test    %rsi, %rsi
    jz      4f                  # no scalar remainder

    .p2align 4
3:  vmovsd -8(%rax), %xmm0      # sreg[i-1]
    vmovsd  (%rax), %xmm1      # sreg[i]
    vmovsd  8(%rax), %xmm2     # sreg[i+1]
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vdivsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx)
    add     $8, %rax
    add     $8, %rdx
    dec     %rsi
    jnz     3b
4:
.endm

# ---------------------------------------------------------------
# void jacobi1d(long tsteps, long n, double *A, double *B)
#   %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
# ---------------------------------------------------------------
jacobi1d:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r14          # r14 = tsteps
    mov     %rsi, %r15          # r15 = n
    mov     %rdx, %r12          # r12 = A
    mov     %rcx, %r13          # r13 = B

    vbroadcastsd .Lconst3(%rip), %ymm15   # ymm15 = 3.0 in all lanes

.Louter:
    PASS    %r12, %r13          # B_i = (A_{i-1} + A_i + A_{i+1}) / 3
    PASS    %r13, %r12          # A_i = (B_{i-1} + B_i + B_{i+1}) / 3
    dec     %r14
    jnz     .Louter

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size   jacobi1d, . - jacobi1d

# ---------------------------------------------------------------
    .section .rodata
    .align 32
.Lconst3:
    .double 3.0
