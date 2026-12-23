# jacobi1d( long tsteps, rdi | long n, rsi | double *A, rdx | double *B, rcx )
# System V AMD64, GNU assembler, AT&T syntax.

.data
.section .rodata
.align 8
.Lc3:
    .double 3.0

.text
.globl jacobi1d
.type jacobi1d, @function
.p2align 4
jacobi1d:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # rbx = n, r12 = A, r13 = B, rdi = tsteps (kept as time-step counter)
    mov     %rsi, %rbx
    mov     %rdx, %r12
    mov     %rcx, %r13

    # r8 = nint = n - 2 (number of interior elements)
    lea     -2(%rsi), %r8
    # r9 = nv = nint & ~3 (elements covered by the vector loop)
    mov     %r8, %r9
    and     $-4, %r9

    # rsi = 8*(n-2): byte offset of the last interior element, scalar-loop limit
    lea     -16(,%rsi,8), %rsi

    # ymm4 = 4 x 3.0 (broadcast from the 8-byte rodata constant, AVX1 only)
    vmovddup .Lc3(%rip), %ymm4

.Ltimestep:
    # phase 1: src = A (r14), dst = B (r15)
    mov     %r12, %r14
    mov     %r13, %r15
    mov     $2, %r10d                 # two phases per time step
    mov     $8, %rcx                  # byte offset of element 1
    lea     1(%r9), %rdx
    sal     $3, %rdx                  # rdx = 8*(nv+1): exclusive vector-loop limit

.Lvloop:
    cmp     %rdx, %rcx
    jae     .Lsloop
    vmovupd -8(%r14,%rcx), %ymm0      # elements j-1 .. j+2
    vmovupd (%r14,%rcx), %ymm1        # elements j   .. j+3
    vmovupd 8(%r14,%rcx), %ymm2       # elements j+1 .. j+4
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vdivpd  %ymm4, %ymm0, %ymm0
    vmovupd %ymm0, (%r15,%rcx)        # dst elements j .. j+3
    add     $32, %rcx
    jmp     .Lvloop

.Lsloop:
    cmp     %rsi, %rcx
    ja      .Lswap
    vmovsd  -8(%r14,%rcx), %xmm0
    vaddsd  (%r14,%rcx), %xmm0, %xmm0
    vaddsd  8(%r14,%rcx), %xmm0, %xmm0
    vdivsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, (%r15,%rcx)
    add     $8, %rcx
    jmp     .Lsloop

.Lswap:
    # swap source and destination for the second phase (dst -> src next pass)
    mov     %r14, %rax
    mov     %r15, %r14
    mov     %rax, %r15
    # reinitialize offset bookkeeping for the second pass
    mov     $8, %rcx
    lea     1(%r9), %rdx
    sal     $3, %rdx
    dec     %r10
    jnz     .Lvloop

    dec     %rdi
    jnz     .Ltimestep

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
.size jacobi1d, .-jacobi1d
