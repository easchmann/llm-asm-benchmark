# jacobi1d -- 1D Jacobi (3-tap) stencil, AVX vectorized.
# void jacobi1d(long tsteps, long n, double *A, double *B)
#   System V AMD64: rdi = tsteps, rsi = n, rdx = A, rcx = B
# GNU assembler, AT&T syntax, x86-64 Linux.
#
# Per time step: B[i] = (A[i-1]+A[i]+A[i+1])/3 for i=1..n-2,
#                A[i] = (B[i-1]+B[i]+B[i+1])/3 for i=1..n-2.
# Elements 0 and n-1 of both arrays are never written (fixed boundaries).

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

    mov     %rsi, %rbx                 # rbx = n
    lea     -16(,%rsi,8), %r15         # r15 = 8*(n-2): byte offset of last interior element
    lea     -2(%rsi), %rsi             # rsi = n - 2  (number of interior elements)
    and     $-4, %rsi                  # rsi = nv = (n-2) & ~3 (elements done by vector loop)
    lea     8(,%rsi,8), %rsi           # rsi = 8*(nv+1): exclusive byte end of vector loop
    mov     %rdi, %r14                 # r14 = tsteps (time-step counter)
    mov     %rdx, %r12                 # r12 = A
    mov     %rcx, %r13                 # r13 = B

    # ymm4 = 3.0 broadcast to all four lanes.
    # Load the 8-byte constant into xmm4, then replicate it into the whole
    # ymm with vbroadcastsd (AVX2). Note: vmovddup with a ymm destination
    # requires a full 256-bit memory operand, so it cannot be used to
    # broadcast a single 8-byte constant.
    vmovsd     .Lc3(%rip), %xmm4       # xmm4 = 3.0 (also used by scalar remainder)
    vbroadcastsd %xmm4, %ymm4          # ymm4 = {3.0, 3.0, 3.0, 3.0}

.Ltimestep:
    mov     %r12, %r10                 # pass 1: src = A (r12), dst = B (r13)
    mov     %r13, %r11
    mov     $2, %r9d                   # two passes per time step

.Lpass:
    mov     %rsi, %rdx                 # rdx = vector-loop exclusive byte end (per pass)
    mov     $8, %rcx                   # rcx = byte offset of element 1
.Lvloop:
    cmp     %rdx, %rcx
    jae     .Lsloop
    vmovupd -8(%r10,%rcx), %ymm0       # src elements j-1 .. j+2
    vmovupd (%r10,%rcx), %ymm1         # src elements j   .. j+3
    vmovupd 8(%r10,%rcx), %ymm2        # src elements j+1 .. j+4
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vdivpd  %ymm4, %ymm0, %ymm0        # / 3.0 element-wise
    vmovupd %ymm0, (%r11,%rcx)         # dst elements j .. j+3
    add     $32, %rcx
    jmp     .Lvloop

.Lsloop:                               # scalar remainder: elements nv+1 .. n-2
    cmp     %r15, %rcx
    ja      .Lswap
    vmovsd  -8(%r10,%rcx), %xmm0       # src[j-1]
    vaddsd  (%r10,%rcx), %xmm0, %xmm0  # + src[j]
    vaddsd  8(%r10,%rcx), %xmm0, %xmm0 # + src[j+1]
    vdivsd  %xmm4, %xmm0, %xmm0        # / 3.0
    vmovsd  %xmm0, (%r11,%rcx)         # dst[j]
    add     $8, %rcx
    jmp     .Lsloop

.Lswap:
    # swap src/dst so the second pass computes (src old dst) -> (old src)
    mov     %r10, %rax
    mov     %r11, %r10
    mov     %rax, %r11
    dec     %r9                        # phases left in this time step
    jnz     .Lpass

    dec     %r14                       # time steps left
    jnz     .Ltimestep

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
.size jacobi1d, .-jacobi1d
