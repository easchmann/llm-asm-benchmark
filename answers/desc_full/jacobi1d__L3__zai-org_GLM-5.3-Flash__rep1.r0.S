# jacobi1d(long tsteps, long n, double *A, double *B)
# Repeated tsteps times:
#   B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0  for 1 <= i <= n-2
#   A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0  for 1 <= i <= n-2
# Uses AVX (4 doubles per vector), scalar tail. AT&T syntax, System V.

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

    mov     %rdi, %r12              # r12 = tsteps (counter)
    mov     %rsi, %r13              # r13 = n
    mov     %rdx, %r14              # r14 = A
    mov     %rcx, %r15              # r15 = B

    # broadcast constant 3.0 into ymm15 (low lane too, for scalar ops)
    movabs  $0x4008000000000000, %rax
    vmovq   %rax, %xmm15
    vbroadcastsd %xmm15, %ymm15

    sub     $16, %r13               # r13 = number of interior elements (n-2), always >= 1

.Ltime_step:
    # ---------- update B from A ----------
    mov     %r13, %r9               # r9 = remaining interior elements
    xor     %eax, %eax              # rax = current interior element index bytes/8 (j)

.LvecB:
    cmp     $4, %r9
    jb      .LtailB
    vmovupd -8(%r14,%rax,8), %ymm0          # A[j-1 .. j+2]
    vmovupd  (%r14,%rax,8), %ymm1           # A[j   .. j+3]
    vmovupd  8(%r14,%rax,8), %ymm2          # A[j+1 .. j+4]
    vaddpd   %ymm0, %ymm1, %ymm1
    vaddpd   %ymm2, %ymm1, %ymm1
    vdivpd   %ymm15, %ymm1, %ymm1
    vmovupd  %ymm1, (%r15,%rax,8)           # B[j .. j+3]
    add      $4, %rax
    sub      $4, %r9
    jmp      .LvecB

.LtailB:
    test     %r9, %r9
    jz       .LdoneB
    vmovsd  -8(%r14,%rax,8), %xmm0          # A[j-1]
    vaddsd   (%r14,%rax,8), %xmm0, %xmm0    # + A[j]
    vaddsd   8(%r14,%rax,8), %xmm0, %xmm0   # + A[j+1]
    vdivsd   %xmm15, %xmm0, %xmm0
    vmovsd   %xmm0, (%r15,%rax,8)           # B[j]
    add      $8, %rax
    dec      %r9
    jmp      .LtailB

.LdoneB:
    # ---------- update A from B ----------
    mov     %r13, %r9
    xor     %eax, %eax

.LvecA:
    cmp     $4, %r9
    jb      .LtailA
    vmovupd -8(%r15,%rax,8), %ymm0          # B[j-1 .. j+2]
    vmovupd  (%r15,%rax,8), %ymm1           # B[j   .. j+3]
    vmovupd  8(%r15,%rax,8), %ymm2          # B[j+1 .. j+4]
    vaddpd   %ymm0, %ymm1, %ymm1
    vaddpd   %ymm2, %ymm1, %ymm1
    vdivpd   %ymm15, %ymm1, %ymm1
    vmovupd  %ymm1, (%r14,%rax,8)           # A[j .. j+3]
    add      $4, %rax
    sub      $4, %r9
    jmp      .LvecA

.LtailA:
    test     %r9, %r9
    jz       .LdoneA
    vmovsd  -8(%r15,%rax,8), %xmm0          # B[j-1]
    vaddsd   (%r15,%rax,8), %xmm0, %xmm0    # + B[j]
    vaddsd   8(%r15,%rax,8), %xmm0, %xmm0   # + B[j+1]
    vdivsd   %xmm15, %xmm0, %xmm0
    vmovsd   %xmm0, (%r14,%rax,8)           # A[j]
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
