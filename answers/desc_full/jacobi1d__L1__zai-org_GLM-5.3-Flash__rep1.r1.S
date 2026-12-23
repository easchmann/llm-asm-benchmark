# void jacobi1d(long tsteps, long n, double *A, double *B)
# GNU assembler, AT&T syntax, x86-64 System V.
# Uses AVX (256-bit) plus scalar SSE2 for the tail element.

    .section .rodata
    .align 8
.Lthree:
    .double 3.0

    .text
    .globl jacobi1d
    .type  jacobi1d, @function

# Registers (per call):
#   rbx  = A base pointer
#   r12  = B base pointer
#   r13  = remaining timesteps
#   r14  = n
#   r15  = byte offset just past the last full 4-double vector chunk
#   r10  = byte offset of the last interior element (n-2)
#   r8   = current byte offset (i*8)
#   ymm3 = broadcasted 3.0 (vector divide)
#   xmm4 = scalar 3.0 (scalar divide)
jacobi1d:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov  %rdx, %rbx                 # A
    mov  %rcx, %r12                 # B
    mov  %rdi, %r13                 # tsteps
    mov  %rsi, %r14                 # n

    # r10 = 8*(n-2): byte offset of last interior element
    mov  %r14, %r10
    shl  $3, %r10
    sub  $16, %r10

    # r15 = 8*(first interior element not covered by full vectors)
    # Full vectors (4 doubles each) start at element 1.
    # Number of full vectors k = floor((n-6)/4) + 1  (when n >= 6).
    # Last vector starts at element 4k+1 and writes 4k+1 .. 4k+4,
    # reading up to element 4k+5 <= n-1 (since 4k <= n-6).
    # So the vector body runs while 8*i < 8*(4k+5) = 32*floor((n-6)/4) + 40.
    mov  %rsi, %rax
    sub  $6, %rax                   # n - 6
    js   .Lsetscalar                # n < 6: no vector body
    and  $-4, %rax                  # 4 * floor((n-6)/4)
    lea  40(,%rax,8), %r15          # 8*rax + 40
    jmp  .Lconst
.Lsetscalar:
    mov  $8, %r15                   # scalar tail starts at element 1
.Lconst:
    vmovsd      .Lthree(%rip), %xmm4
    vbroadcastsd .Lthree(%rip), %ymm3

.Ltimestep:
    # ---------------- Phase 1: B[i] = (A[i-1]+A[i]+A[i+1]) / 3 ----------------
    mov  $8, %r8                    # byte offset of element 1
.Lvec1:
    cmp  %r15, %r8
    jae  .Lsca1
    vmovupd      -8(%rbx,%r8), %ymm0     # A[i-1 .. i+2]
    vmovupd      (%rbx,%r8),   %ymm1     # A[i   .. i+3]
    vmovupd      8(%rbx,%r8),  %ymm2     # A[i+1 .. i+4]
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vdivpd %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%r12,%r8)
    add  $32, %r8
    jmp  .Lvec1
.Lsca1:
    cmp  %r10, %r8
    ja   .Lphase2
    movsd -8(%rbx,%r8), %xmm0
    addsd (%rbx,%r8),   %xmm0
    addsd 8(%rbx,%r8),  %xmm0
    divsd %xmm4, %xmm0
    movsd %xmm0, (%r12,%r8)
    add  $8, %r8
    jmp  .Lsca1

    # ---------------- Phase 2: A[i] = (B[i-1]+B[i]+B[i+1]) / 3 ----------------
.Lphase2:
    mov  $8, %r8
.Lvec2:
    cmp  %r15, %r8
    jae  .Lsca2
    vmovupd      -8(%r12,%r8), %ymm0
    vmovupd      (%r12,%r8),   %ymm1
    vmovupd      8(%r12,%r8),  %ymm2
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vdivpd %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%rbx,%r8)
    add  $32, %r8
    jmp  .Lvec2
.Lsca2:
    cmp  %r10, %r8
    ja   .Lendstep
    movsd -8(%r12,%r8), %xmm0
    addsd (%r12,%r8),   %xmm0
    addsd 8(%r12,%r8),  %xmm0
    divsd %xmm4, %xmm0
    movsd %xmm0, (%rbx,%r8)
    add  $8, %r8
    jmp  .Lsca2

.Lendstep:
    dec  %r13
    jnz  .Ltimestep

    vzeroupper
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    ret

    .size jacobi1d, .-jacobi1d
