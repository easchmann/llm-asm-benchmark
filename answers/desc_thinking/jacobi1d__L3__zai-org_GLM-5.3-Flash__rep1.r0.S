# =============================================================================
# void jacobi1d(long tsteps, long n, double *A, double *B)
#
# System V AMD64 ABI, GNU assembler, AT&T syntax.
# Uses AVX (256-bit doubles). No AVX-512, no external calls.
#
# Per timestep:
#   B[j] = (A[j-1] + A[j] + A[j+1]) / 3.0   for 1 <= j <= n-2
#   A[j] = (B[j-1] + B[j] + B[j+1]) / 3.0   for 1 <= j <= n-2
# Elements 0 and n-1 of both arrays are left untouched.
#
# Register usage:
#   rbx = tsteps counter (callee-saved)
#   r12 = A base pointer (callee-saved)
#   r13 = B base pointer (callee-saved)
#   rsi = m = n-2 (number of interior elements per array)
#   rax = loop index k (0 .. m-1), element j = k+1
#   r8  = number of elements handled by the vector loop (m rounded down to
#         a multiple of 4)
#   xmm14 = scalar 3.0, ymm15 = broadcast 3.0 (constants)
# =============================================================================

    .text
    .globl  jacobi1d
    .type   jacobi1d, @function

# ---------------------------------------------------------------------------
# Macro: STENCIL base, dst
#
# For k = 0 .. m-1:
#     dst[k+1] = (base[k] + base[k+1] + base[k+2]) / 3.0
#
# Vector loop: 4 elements per iteration with three overlapping 256-bit
# loads.  For outputs j = i..i+3 the sums are formed from
#   load0 = src[i-1 .. i+2], load1 = src[i .. i+3], load2 = src[i+1 .. i+4]
# summed lane-wise, which yields exactly (src[j-1]+src[j]+src[j+1]) in
# lane j-i.  A scalar loop handles the remaining m % 4 elements.
# ---------------------------------------------------------------------------
    .macro STENCIL base, dst
    mov     %rsi, %r8               # r8 = m & ~3  (vector element count)
    and     $-4, %r8
    xor     %eax, %eax              # k = 0
    jmp     .Lchk_v\@
.Lvec\@:
    vmovupd (\base,%rax,8), %ymm0   # src[k .. k+3]
    vmovupd 8(\base,%rax,8), %ymm1  # src[k+1 .. k+4]
    vmovupd 16(\base,%rax,8), %ymm2 # src[k+2 .. k+5]
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0     # neighbour sum, per output element
    vdivpd  %ymm15, %ymm0, %ymm0    # divide by 3.0
    vmovupd %ymm0, 8(\dst,%rax,8)   # dst[k+1 .. k+4]  (interior elements)
    add     $4, %rax
.Lchk_v\@:
    cmp     %r8, %rax
    jb      .Lvec\@

    mov     %r8, %rax               # k = vector count, scalar tail remainder
    jmp     .Lchk_s\@
.Lscl\@:
    vmovsd  (\base,%rax,8), %xmm0
    vaddsd  8(\base,%rax,8), %xmm0, %xmm0
    vaddsd  16(\base,%rax,8), %xmm0, %xmm0
    vdivsd  %xmm14, %xmm0, %xmm0
    vmovsd  %xmm0, 8(\dst,%rax,8)
    inc     %rax
.Lchk_s\@:
    cmp     %rsi, %rax
    jb      .Lscl\@
    .endm

# ---------------------------------------------------------------------------
jacobi1d:
    push    %rbx
    push    %r12
    push    %r13

    mov     %rdi, %rbx              # rbx = tsteps
    mov     %rdx, %r12              # r12 = A
    mov     %rcx, %r13              # r13 = B
    sub     $2, %rsi                # rsi = m = n - 2 (interior count)

    # Load constant 3.0 (scalar and broadcast)
    vmovsd  .Lc3(%rip), %xmm14      # xmm14 = 3.0
    vbroadcastsd %xmm14, %ymm15     # ymm15 = {3.0, 3.0, 3.0, 3.0}  (AVX2)

.Ltimestep:
    STENCIL %r12, %r13              # B interior <- neighbours of A
    STENCIL %r13, %r12              # A interior <- neighbours of B
    dec     %rbx
    jnz     .Ltimestep

    pop     %r13
    pop     %r12
    pop     %rbx
    ret
    .size   jacobi1d, . - jacobi1d

# ---------------------------------------------------------------------------
    .section .rodata
    .align  8
.Lc3:
    .quad   0x4008000000000000      # double-precision 3.0
