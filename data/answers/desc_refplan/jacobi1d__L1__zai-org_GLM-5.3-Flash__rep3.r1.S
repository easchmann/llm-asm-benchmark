# void jacobi1d(long tsteps, long n, double *A, double *B)
# GNU assembler, AT&T syntax, x86-64 System V.
#
# Registers:
#   %rdi: tsteps, converted to number of half-steps = 2 * tsteps
#   %rsi: n
#   %rdx: source pointer (starts as A = first argument)
#   %rcx: destination pointer (starts as B = last argument)
#   %rax: interior index i
#   %r8:  1 + ((n-2) & ~3), end of the vector part (exclusive loop bound)
#   %r9:  n - 1, exclusive end of the interior
#   %ymm2: 3.0 broadcast to four lanes
#   %ymm0/%ymm1, %xmm0: temporaries
#
# Each half-step computes dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0
# for i in 1..n-2, then the two pointers are swapped. After an even
# number of half-steps the pointers are back to A and B.

    .text
    .globl jacobi1d

    .section .rodata
    .align 8
.Lthree:
    .double 3.0

    .text
jacobi1d:
    lea     (%rdi,%rdi), %rdi       # number of half-steps = 2 * tsteps
    lea     -1(%rsi), %r9           # r9 = n - 1
    mov     %rsi, %r8
    sub     $2, %r8
    and     $-4, %r8
    add     $1, %r8                 # r8 = 1 + ((n-2) & ~3)
    vbroadcastsd .Lthree(%rip), %ymm2

.Lhalf:
    # ---- vector part: i = 1, 5, 9, ... while i < r8 ----
    mov     $1, %rax
    cmp     %r8, %rax
    jae     .Lscalar
.Lvec:
    vmovupd -8(%rdx,%rax,8), %ymm0      # src[i-1..i+2]
    vmovupd 0(%rdx,%rax,8), %ymm1       # src[i..i+3]
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd 8(%rdx,%rax,8), %ymm1       # src[i+1..i+4]
    vaddpd  %ymm1, %ymm0, %ymm0
    vdivpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, 0(%rcx,%rax,8)       # dst[i..i+3]
    add     $4, %rax
    cmp     %r8, %rax
    jb      .Lvec

.Lscalar:
    # ---- scalar tail: i = r8 ... n-2 ----
    cmp     %r9, %rax
    jae     .Ldone
.Lsloop:
    vmovsd  -8(%rdx,%rax,8), %xmm0
    vaddsd  0(%rdx,%rax,8), %xmm0, %xmm0
    vaddsd  8(%rdx,%rax,8), %xmm0, %xmm0
    vdivsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, 0(%rcx,%rax,8)
    inc     %rax
    cmp     %r9, %rax
    jb      .Lsloop

.Ldone:
    # swap source and destination pointers
    mov     %rdx, %r10
    mov     %rcx, %rdx
    mov     %r10, %rcx
    dec     %rdi
    jnz     .Lhalf

    vzeroupper
    ret
