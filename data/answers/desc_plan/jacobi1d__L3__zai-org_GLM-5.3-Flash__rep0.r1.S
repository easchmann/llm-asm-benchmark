# jacobi1d(long tsteps, long n, double *A, double *B)
#
# Repeat tsteps times:
#   B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0   for i = 1..n-2
#   A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0   for i = 1..n-2
#
# Elements 0 and n-1 of both arrays are left untouched (fixed boundaries).
#
# GNU assembler, AT&T syntax, System V ABI, x86-64 Linux.
# Uses AVX (256-bit) instructions only, no AVX-512, no calls.

    .text
    .globl  jacobi1d
    .type   jacobi1d, @function
jacobi1d:
    # Callee-saved registers used: rbx, rbp, r12, r13, r14, r15
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp

    # Arguments
    mov     %rdi, %r12              # r12 = tsteps (countdown)
    mov     %rdx, %r14              # r14 = source array (A first)
    mov     %rcx, %r15              # r15 = destination array (B first)
    lea     -2(%rsi), %rax          # rax = n-2 (guaranteed >= 1)
    mov     %rax, %rbp
    shr     $2, %rbp                # rbp = number of 4-wide vector iterations
    shl     $3, %rax
    mov     %rax, %r13              # r13 = 8*(n-2): last interior byte offset

    # Constants
    vbroadcastsd .LC3(%rip), %ymm3  # ymm3 = {3.0, 3.0, 3.0, 3.0}
    vmovsd  .LC3(%rip), %xmm4       # xmm4 = 3.0 for the scalar loop

.Louter:                            # time-step loop (do-while; tsteps >= 1)
    mov     $2, %r8                 # two sweeps per time step
.Lphase:
    mov     $8, %rbx                # cursor: byte offset of first interior element

    # ---- vector loop: 4 interior elements per iteration ----
    test    %rbp, %rbp
    jz      .Lskipvec
    mov     %rbp, %r9               # fresh counter for each sweep
.Lvec:
    vmovupd -8(%r14,%rbx), %ymm0        # src[i-1 .. i+2]
    vaddpd  (%r14,%rbx), %ymm0, %ymm0   # + src[i .. i+3]
    vaddpd  8(%r14,%rbx), %ymm0, %ymm0  # + src[i+1 .. i+4]
    vdivpd  %ymm3, %ymm0, %ymm0         # divide by 3.0
    vmovupd %ymm0, (%r15,%rbx)          # dst[i .. i+3]
    add     $32, %rbx
    dec     %r9
    jnz     .Lvec
.Lskipvec:

    # ---- scalar remainder loop (while-style: skipped if nothing left) ----
    cmp     %r13, %rbx
    ja      .Lendphase
.Lscal:
    vmovsd  -8(%r14,%rbx), %xmm0        # src[i-1]
    vaddsd  (%r14,%rbx), %xmm0, %xmm0   # + src[i]
    vaddsd  8(%r14,%rbx), %xmm0, %xmm0  # + src[i+1]
    vdivsd  %xmm4, %xmm0, %xmm0         # divide by 3.0
    vmovsd  %xmm0, (%r15,%rbx)          # dst[i]
    add     $8, %rbx
    cmp     %r13, %rbx
    jbe     .Lscal
.Lendphase:

    xchg    %r14, %r15              # swap source/destination for next sweep
    dec     %r8
    jnz     .Lphase
    dec     %r12
    jnz     .Louter

    vzeroupper
    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size   jacobi1d, .-jacobi1d

    .section .rodata
    .align 8
.LC3:
    .quad 0x4008000000000000        # 3.0
