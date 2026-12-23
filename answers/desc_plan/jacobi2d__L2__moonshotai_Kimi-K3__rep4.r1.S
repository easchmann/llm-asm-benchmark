# jacobi2d.S
#
# void jacobi2d(long tsteps, long n, double *A, double *B)
#
#   rdi = tsteps
#   rsi = n
#   rdx = A
#   rcx = B
#
# 5-point Jacobi stencil on the interior (1..n-2) of two n x n row-major
# double matrices. Each time step:
#   B(i,j) = 0.2*(A(i,j)+A(i,j-1)+A(i,j+1)+A(i+1,j)+A(i-1,j))
#   A(i,j) = 0.2*(B(i,j)+B(i,j-1)+B(i,j+1)+B(i+1,j)+B(i-1,j))
# Borders are only read, never written.
#
# Register allocation after the prologue:
#   rdi = time-step counter (counts down)
#   rsi = n-2                 (interior rows = interior columns)
#   rdx = A base (never modified)
#   rcx = B base (never modified)
#   r8  = 8*n                 (row stride in bytes, "south" offset)
#   r13 = -8*n                ("north" offset)
#   r9  = (n-2) >> 2          (full 4-wide vector iterations per row)
#   r11 = (n-2) & 3           (leftover scalar columns per row)
#   rax = p, cursor in source array, always at the "center" element
#   r10 = q, cursor in destination array (same element index)
#   rbx = row counter
#   r12 = column counter
#   ymm7/xmm7 = 0.2 broadcast in all lanes (xmm7 low lane for scalar work)

    .text
    .globl  jacobi2d
    .type   jacobi2d, @function

# ---------------------------------------------------------------------------
# One full sweep: dest(i,j) = 0.2*sum(5-point stencil of src), interior only.
# \@ makes every label unique per macro instantiation.
# ---------------------------------------------------------------------------
.macro SWEEP src, dst
    lea     8(\src, %r8), %rax        # p = src + 8n + 8 = element (1,1)
    lea     8(\dst, %r8), %r10        # q = dst + 8n + 8 = element (1,1)
    mov     %rsi, %rbx                # rbx = n-2 interior rows
.Lsweep_row\@:
    # ---- vector phase: (n-2)>>2 groups of 4 consecutive columns ----
    mov     %r9, %r12
    test    %r12, %r12
    jz      .Lsweep_tail\@
.Lsweep_vec\@:
    vmovupd (%rax),      %ymm0        # center  (i, j..j+3)
    vmovupd -8(%rax),    %ymm1        # west    (i, j-1..)
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd 8(%rax),     %ymm1        # east    (i, j+1..)
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%rax, %r8), %ymm1        # south   (i+1, j..)
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%rax, %r13), %ymm1       # north   (i-1, j..)
    vaddpd  %ymm1, %ymm0, %ymm0
    vmulpd  %ymm7, %ymm0, %ymm0       # * 0.2
    vmovupd %ymm0, (%r10)
    add     $32, %rax
    add     $32, %r10
    dec     %r12
    jnz     .Lsweep_vec\@
.Lsweep_tail\@:
    # ---- scalar phase: (n-2)&3 leftover columns ----
    mov     %r11, %r12
    test    %r12, %r12
    jz      .Lsweep_row_end\@
.Lsweep_scalar\@:
    vmovsd  (%rax),      %xmm0        # center
    vmovsd  -8(%rax),    %xmm1        # west
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  8(%rax),     %xmm1        # east
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  (%rax, %r8), %xmm1        # south
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  (%rax, %r13), %xmm1       # north
    vaddsd  %xmm1, %xmm0, %xmm0
    vmulsd  %xmm7, %xmm0, %xmm0       # * 0.2
    vmovsd  %xmm0, (%r10)
    add     $8, %rax
    add     $8, %r10
    dec     %r12
    jnz     .Lsweep_scalar\@
.Lsweep_row_end\@:
    # p/q now sit at column n-1 of row i; +16 bytes lands on column 1
    # of row i+1, skipping the two border elements.
    add     $16, %rax
    add     $16, %r10
    dec     %rbx
    jnz     .Lsweep_row\@
.endm

# ---------------------------------------------------------------------------
    .p2align 4
jacobi2d:
    push    %rbx
    push    %r12
    push    %r13

    mov     %rsi, %r8                 # r8 = n
    shl     $3, %r8                   # r8 = 8*n (row stride, "south")
    mov     %r8, %r13
    neg     %r13                      # r13 = -8*n ("north")

    lea     -2(%rsi), %rsi            # rsi = n-2 (interior extent, >= 1)
    mov     %rsi, %r9
    shr     $2, %r9                   # r9 = (n-2) >> 2
    mov     %rsi, %r11
    and     $3, %r11                  # r11 = (n-2) & 3

    vbroadcastsd .LC0(%rip), %ymm7    # ymm7 = {0.2, 0.2, 0.2, 0.2}

    test    %rdi, %rdi                # guard (spec: tsteps >= 1)
    jle     .Ldone
    .p2align 4
.Ltloop:
    SWEEP   %rdx, %rcx                # B = stencil(A)
    SWEEP   %rcx, %rdx                # A = stencil(B)
    dec     %rdi
    jnz     .Ltloop

.Ldone:
    vzeroupper
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
    .size   jacobi2d, .-jacobi2d

# ---------------------------------------------------------------------------
    .section .rodata
    .p2align 3
.LC0:
    .double 0.2

    .section .note.GNU-stack,"",@progbits
