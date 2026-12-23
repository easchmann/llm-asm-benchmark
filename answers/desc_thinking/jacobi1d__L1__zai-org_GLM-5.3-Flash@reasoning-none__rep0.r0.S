/* call-id: 865566 */
#
# jacobi1d - 1-D Jacobi stencil kernel
#
#   void jacobi1d(long tsteps, long n, double *A, double *B)
#
# repeat tsteps times:
#     for i = 1 .. n-2 :  B[i] = (A[i-1] + A[i] + A[i+1]) / 3
#     for i = 1 .. n-2 :  A[i] = (B[i-1] + B[i] + B[i+1]) / 3
#
# Elements 0 and n-1 of both arrays are never written (fixed boundaries).
#
# System V AMD64 arguments:  rdi = tsteps, rsi = n, rdx = A, rcx = B
#

    .text

# ----------------------------------------------------------------------
# macro STENCIL src, dst
#
#   dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0    for i = 1 .. n-2
#
#   expects: %r14 = n, base pointers of src/dst in 64-bit registers
#   clobbers: rax, rdx, rsi, rdi, r10, xmm0-3/ymm0-3 (all volatile)
#
#   The additions are performed in the same (left-to-right) order as the
#   scalar C expression and an actual IEEE division by 3.0 is used, so
#   the results are bit-exact with the scalar reference.
# ----------------------------------------------------------------------
.macro STENCIL src, dst
    mov     %r14, %rax
    sub     $2, %rax               # m = n - 2  (number of interior elements, >= 1)
    mov     %rax, %r10             # r10 = m
    and     $-4, %rax              # rax = m & ~3  (elements done vectorized)
    mov     %rax, %rdx
    shr     $2, %rdx               # rdx = number of 4-lane chunks

    lea     (\src), %rsi           # rsi -> src[i-1], starting with i = 1
    lea     8(\dst), %rdi          # rdi -> dst[i],   starting with i = 1

    vmovapd .Lconst3(%rip), %ymm3  # ymm3 = 3.0 | 3.0 | 3.0 | 3.0

    test    %rdx, %rdx
    jz      2f
1:  vmovupd  (%rsi), %ymm0         # src[i-1 .. i+2]
    vmovupd  8(%rsi), %ymm1        # src[i   .. i+3]
    vmovupd 16(%rsi), %ymm2        # src[i+1 .. i+4]
    vaddpd  %ymm1, %ymm0, %ymm0    # (src[j-1] + src[j])
    vaddpd  %ymm2, %ymm0, %ymm0    #  + src[j+1]
    vdivpd  %ymm3, %ymm0, %ymm0    #  / 3.0
    vmovupd %ymm0, (%rdi)
    add     $32, %rsi
    add     $32, %rdi
    dec     %rdx
    jnz     1b

2:  sub     %rax, %r10             # tail = m - (m & ~3), i.e. 0..3 elements
    jz      3f
4:  movsd   (%rsi), %xmm0
    addsd   8(%rsi), %xmm0
    addsd  16(%rsi), %xmm0
    divsd   %xmm3, %xmm0
    movsd   %xmm0, (%rdi)
    add     $8, %rsi
    add     $8, %rdi
    dec     %r10
    jnz     4b
3:
.endm

# ----------------------------------------------------------------------
    .globl  jacobi1d
    .p2align 4
    .type   jacobi1d, @function
jacobi1d:
    push    %rbp                   # five pushes keep rsp 16-byte aligned
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r15             # tsteps
    mov     %rsi, %r14             # n
    mov     %rdx, %r12             # A
    mov     %rcx, %r13             # B

    test    %r15, %r15
    jz      .Ldone

.Ltime_loop:
    STENCIL %r12, %r13             # B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    STENCIL %r13, %r12             # A[i] = (B[i-1] + B[i] + B[i+1]) / 3
    dec     %r15
    jnz     .Ltime_loop

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    ret
    .size   jacobi1d, .-jacobi1d

# ----------------------------------------------------------------------
# constant: four lanes of 3.0 (32-byte aligned for vmovapd)
    .section .rodata
    .p2align 5
.Lconst3:
    .double 3.0, 3.0, 3.0, 3.0
