# ----------------------------------------------------------------------------
# jacobi2d(long tsteps, long n, double *A, double *B)
#
# 5-point Jacobi stencil.  Per timestep:  B = stencil(A);  A = stencil(B).
# Implemented as 2*tsteps single sweeps alternating src/dst base pointers,
# with all five source reads taken from the untouched source array (true
# Jacobi semantics).  Only interior elements (1 <= i,j <= n-2) are written;
# borders of both A and B are never touched.
#
# System V AMD64:  rdi = tsteps, rsi = n, rdx = A, rcx = B
# GNU assembler, AT&T syntax.  AVX (256-bit) path if available at runtime,
# otherwise an SSE2 path.  No AVX-512, no external calls.
# ----------------------------------------------------------------------------
    .text
    .globl  jacobi2d
    .type   jacobi2d, @function

jacobi2d:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rsi, %r13              # r13 = n
    mov     %rsi, %r14
    shl     $3, %r14                # r14 = row stride in bytes (n*8)
    lea     (%rdi,%rdi), %r15       # r15 = 2*tsteps (number of sweeps)

    # -------------------- runtime ISA detection --------------------
    # AVX requires: CPUID.1:ECX.AVX (bit 28), OSXSAVE (bit 27),
    # and XCR0 with both XMM (bit 1) and YMM (bit 2) state enabled.
    mov     $1, %eax
    cpuid
    and     $0x18000000, %ecx       # OSXSAVE | AVX
    cmp     $0x18000000, %ecx
    jne     .Lsse_init
    xor     %ecx, %ecx
    xgetbv                          # XCR0 -> edx:eax
    and     $0x6, %eax              # XMM | YMM state enabled
    cmp     $0x6, %eax
    jne     .Lsse_init

    # ==================== AVX (4 doubles per iteration) =============
    vbroadcastsd .LC0(%rip), %ymm15 # broadcast 0.2
    mov     %rdx, %rbx              # rbx = src = A
    mov     %rcx, %r12              # r12 = dst = B

.Lsweep_avx:
    # dst pointer: element (1,1) of dst = dst + stride + 8
    mov     %r12, %rdi
    add     %r14, %rdi
    add     $8, %rdi
    # up-row   pointer: src + 0*stride + 8            (row i-1, j=1)
    mov     %rbx, %rsi
    add     $8, %rsi
    # center row pointer: src + 1*stride + 8          (row i,   j=1)
    mov     %rbx, %rdx
    add     %r14, %rdx
    add     $8, %rdx
    # down-row pointer: src + 2*stride + 8            (row i+1, j=1)
    mov     %rbx, %rcx
    add     %r14, %rcx
    add     %r14, %rcx
    add     $8, %rcx

    mov     %r13, %r9
    sub     $2, %r9                 # r9 = number of interior rows (n-2)
    jz      .Lavx_sweepdone

.Lavx_row:
    mov     %r13, %r8
    sub     $2, %r8                 # r8 = m = n-2 interior elements
    mov     %r8, %rax
    shr     $2, %rax                # rax = k = m / 4  (vector count)
    and     $3, %r8                 # r8  = r = m % 4  (scalar tail)

    test    %rax, %rax
    jz      .Lavx_tailchk
.Lavx_main:
    # Per lane, exact reference order: center + left + right + down + up, * 0.2
    vmovupd (%rdx), %ymm0           # center values
    vaddpd  -8(%rdx), %ymm0, %ymm0  # + left neighbors
    vaddpd  8(%rdx), %ymm0, %ymm0   # + right neighbors
    vaddpd  (%rcx), %ymm0, %ymm0    # + row below
    vaddpd  (%rsi), %ymm0, %ymm0    # + row above
    vmulpd  %ymm15, %ymm0, %ymm0    # * 0.2
    vmovupd %ymm0, (%rdi)
    add     $32, %rdi
    add     $32, %rsi
    add     $32, %rdx
    add     $32, %rcx
    dec     %rax
    jnz     .Lavx_main

.Lavx_tailchk:
    test    %r8, %r8
    jz      .Lavx_rowadv
.Lavx_tail:
    vmovsd  (%rdx), %xmm0
    vaddsd  -8(%rdx), %xmm0, %xmm0
    vaddsd  8(%rdx), %xmm0, %xmm0
    vaddsd  (%rcx), %xmm0, %xmm0
    vaddsd  (%rsi), %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi)
    add     $8, %rdi
    add     $8, %rsi
    add     $8, %rdx
    add     $8, %rcx
    dec     %r8
    jnz     .Lavx_tail

.Lavx_rowadv:
    add     %r14, %rdi              # advance all row pointers by n*8
    add     %r14, %rsi
    add     %r14, %rdx
    add     %r14, %rcx
    dec     %r9
    jnz     .Lavx_row

.Lavx_sweepdone:
    xchg    %rbx, %r12              # swap src/dst for next sweep
    dec     %r15
    jnz     .Lsweep_avx
    vzeroupper
    jmp     .Ldone

    # ==================== SSE2 (2 doubles per iteration) ============
.Lsse_init:
    movsd   .LC0(%rip), %xmm15      # broadcast 0.2
    mov     %rdx, %rbx              # rbx = src = A
    mov     %rcx, %r12              # r12 = dst = B

.Lsweep_sse:
    mov     %r12, %rdi
    add     %r14, %rdi
    add     $8, %rdi
    mov     %rbx, %rsi
    add     $8, %rsi
    mov     %rbx, %rdx
    add     %r14, %rdx
    add     $8, %rdx
    mov     %rbx, %rcx
    add     %r14, %rcx
    add     %r14, %rcx
    add     $8, %rcx

    mov     %r13, %r9
    sub     $2, %r9                 # r9 = number of interior rows (n-2)
    jz      .Lsse_sweepdone

.Lsse_row:
    mov     %r13, %r8
    sub     $2, %r8                 # r8 = m = n-2 interior elements
    mov     %r8, %rax
    shr     $1, %rax                # rax = k = m / 2  (vector count)
    and     $1, %r8                 # r8  = r = m % 2  (scalar tail)

    test    %rax, %rax
    jz      .Lsse_tailchk
.Lsse_main:
    movupd  (%rdx), %xmm0           # center values
    movupd  -8(%rdx), %xmm1         # left neighbors
    movupd  8(%rdx), %xmm2          # right neighbors
    movupd  (%rsi), %xmm3           # row above
    movupd  (%rcx), %xmm4           # row below
    addpd   %xmm1, %xmm0            # center + left
    addpd   %xmm2, %xmm0            # + right
    addpd   %xmm4, %xmm0            # + row below
    addpd   %xmm3, %xmm0            # + row above
    mulpd   %xmm15, %xmm0           # * 0.2
    movupd  %xmm0, (%rdi)
    add     $16, %rdi
    add     $16, %rsi
    add     $16, %rdx
    add     $16, %rcx
    dec     %rax
    jnz     .Lsse_main

.Lsse_tailchk:
    test    %r8, %r8
    jz      .Lsse_rowadv
.Lsse_tail:
    movsd   (%rdx), %xmm0
    addsd   -8(%rdx), %xmm0
    addsd   8(%rdx), %xmm0
    addsd   (%rcx), %xmm0
    addsd   (%rsi), %xmm0
    mulsd   %xmm15, %xmm0
    movsd   %xmm0, (%rdi)
    add     $8, %rdi
    add     $8, %rsi
    add     $8, %rdx
    add     $8, %rcx
    dec     %r8
    jnz     .Lsse_tail

.Lsse_rowadv:
    add     %r14, %rdi
    add     %r14, %rsi
    add     %r14, %rdx
    add     %r14, %rcx
    dec     %r9
    jnz     .Lsse_row

.Lsse_sweepdone:
    xchg    %rbx, %r12              # swap src/dst for next sweep
    dec     %r15
    jnz     .Lsweep_sse

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size   jacobi2d, .-jacobi2d

    .section .rodata
    .align 8
.LC0:
    .double 0.2
