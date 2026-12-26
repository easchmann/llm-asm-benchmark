# jacobi1d(long tsteps, long n, double *A, double *B)
# Repeat tsteps times:
#   B[i] = 0.33333 * (A[i-1] + A[i] + A[i+1])   for 1 <= i <= n-2
#   A[i] = 0.33333 * (B[i-1] + B[i] + B[i+1])   for 1 <= i <= n-2
# Elements 0 and n-1 of both arrays are left untouched.
#
# Matches the PolyBench jacobi-1d reference exactly:
#   sum computed as (A[i-1] + A[i]) + A[i+1], then multiplied by 0.33333
#   (no division -- dividing by 3.0 gives different rounding).
#
# AVX vectorized (4 doubles/iteration), scalar tail.
# r14 points at A[1] (first interior element), r15 at B[1], so that
# all loads at -8(%r14,...) / 8(%r14,...) reference existing elements.
#
# AT&T syntax, System V x86-64 Linux, GNU assembler.

    .text
    .globl  jacobi1d
    .p2align 4
jacobi1d:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r12              # r12 = tsteps (loop counter)
    mov     %rsi, %r13              # r13 = n
    mov     %rdx, %r14              # r14 = A
    mov     %rcx, %r15              # r15 = B
    add     $8, %r14                # r14 = &A[1]  (first interior element)
    add     $8, %r15                # r15 = &B[1]  (first interior element)
    sub     $2, %r13                # r13 = number of interior elements (n-2), >= 1

    vbroadcastsd .Lthird(%rip), %ymm15  # ymm15 = {0.33333, ..., 0.33333}

.Ltime_step:
    # ---------- update interior of B from A ----------
    mov     %r13, %r9               # r9 = remaining interior elements
    xor     %eax, %eax              # rax = interior element index

.LvecB:
    cmp     $4, %r9
    jb      .LtailB
    vmovupd -8(%r14,%rax,8), %ymm0          # A[i-1 .. i+2]
    vmovupd  (%r14,%rax,8), %ymm1           # A[i   .. i+3]
    vmovupd  8(%r14,%rax,8), %ymm2          # A[i+1 .. i+4]
    vaddpd   %ymm0, %ymm1, %ymm1            # (A[i-1] + A[i])
    vaddpd   %ymm2, %ymm1, %ymm1            # + A[i+1]
    vmulpd   %ymm15, %ymm1, %ymm1           # * 0.33333
    vmovupd  %ymm1, (%r15,%rax,8)           # B[i .. i+3] (interior only)
    add      $4, %rax
    sub      $4, %r9
    jmp      .LvecB

.LtailB:
    test     %r9, %r9
    jz       .LdoneB
    vmovsd  -8(%r14,%rax,8), %xmm0          # A[i-1]
    vaddsd   (%r14,%rax,8), %xmm0, %xmm0    # + A[i]
    vaddsd   8(%r14,%rax,8), %xmm0, %xmm0   # + A[i+1]
    vmulsd   %xmm15, %xmm0, %xmm0           # * 0.33333
    vmovsd   %xmm0, (%r15,%rax,8)           # B[i]
    add      $8, %rax
    dec      %r9
    jmp      .LtailB

.LdoneB:
    # ---------- update interior of A from B ----------
    mov     %r13, %r9
    xor     %eax, %eax

.LvecA:
    cmp     $4, %r9
    jb      .LtailA
    vmovupd -8(%r15,%rax,8), %ymm0          # B[i-1 .. i+2]
    vmovupd  (%r15,%rax,8), %ymm1           # B[i   .. i+3]
    vmovupd  8(%r15,%rax,8), %ymm2          # B[i+1 .. i+4]
    vaddpd   %ymm0, %ymm1, %ymm1            # (B[i-1] + B[i])
    vaddpd   %ymm2, %ymm1, %ymm1            # + B[i+1]
    vmulpd   %ymm15, %ymm1, %ymm1           # * 0.33333
    vmovupd  %ymm1, (%r14,%rax,8)           # A[i .. i+3] (interior only)
    add      $4, %rax
    sub      $4, %r9
    jmp      .LvecA

.LtailA:
    test     %r9, %r9
    jz       .LdoneA
    vmovsd  -8(%r15,%rax,8), %xmm0          # B[i-1]
    vaddsd   (%r15,%rax,8), %xmm0, %xmm0    # + B[i]
    vaddsd   8(%r15,%rax,8), %xmm0, %xmm0   # + B[i+1]
    vmulsd   %xmm15, %xmm0, %xmm0           # * 0.33333
    vmovsd   %xmm0, (%r14,%rax,8)           # A[i]
    add      $8, %rax
    dec      %r9
    jmp      .LtailA

.LdoneA:
    dec     %r12
    jnz     .Ltime_step

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .section .rodata
    .p2align 3
.Lthird:
    .double 0.33333
