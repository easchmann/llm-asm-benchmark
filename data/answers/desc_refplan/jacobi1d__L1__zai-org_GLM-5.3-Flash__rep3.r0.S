# void jacobi1d(long tsteps, long n, double *A, double *B)
# GNU assembler, AT&T syntax, x86-64 System V.
#
# Registers:
#   rdi: tsteps, converted to number of half-steps = 2 * tsteps
#   rsi: n
#   rdx: source pointer (starts as A)
#   rcx: destination pointer (starts as B)
#   rax: interior index i
#   r8:  1 + ((n-2) & ~3), end of the vector part (exclusive loop bound)
#   r9:  n - 1, exclusive end of the interior
#   ymm2: 3.0 broadcast to four lanes
#   ymm0/ymm1, xmm0: temporaries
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
    lea     rdi, [rdi + rdi]        # number of half-steps = 2 * tsteps
    lea     r9,  [rsi - 1]          # r9 = n - 1
    mov     r8,  rsi
    sub     r8,  2
    and     r8,  -4
    add     r8,  1                  # r8 = 1 + ((n-2) & ~3)
    vbroadcastsd ymm2, [rip + .Lthree]

.Lhalf:
    # ---- vector part: i = 1, 5, 9, ... while i < r8 ----
    mov     rax, 1
    cmp     rax, r8
    jae     .Lscalar
.Lvec:
    vmovupd ymm0, [rdx + 8*rax - 8]     # src[i-1..i+2]
    vmovupd ymm1, [rdx + 8*rax]         # src[i..i+3]
    vaddpd  ymm0, ymm0, ymm1
    vmovupd ymm1, [rdx + 8*rax + 8]     # src[i+1..i+4]
    vaddpd  ymm0, ymm0, ymm1
    vdivpd  ymm0, ymm0, ymm2
    vmovupd [rcx + 8*rax], ymm0         # dst[i..i+3]
    add     rax, 4
    cmp     rax, r8
    jb      .Lvec

.Lscalar:
    # ---- scalar tail: i = r8 ... n-2 ----
    cmp     rax, r9
    jae     .Ldone
.Lsloop:
    vmovsd  xmm0, [rdx + 8*rax - 8]
    vaddsd  xmm0, xmm0, [rdx + 8*rax]
    vaddsd  xmm0, xmm0, [rdx + 8*rax + 8]
    vdivsd  xmm0, xmm0, xmm2
    vmovsd  [rcx + 8*rax], xmm0
    inc     rax
    cmp     rax, r9
    jb      .Lsloop

.Ldone:
    # swap source and destination pointers
    mov     r10, rdx
    mov     rdx, rcx
    mov     rcx, r10
    dec     rdi
    jnz     .Lhalf

    vzeroupper
    ret
