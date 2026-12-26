# =============================================================================
# jacobi2d.S
#
# void jacobi2d(long tsteps, long n, double *A, double *B)
#
#   for (t = 0; t < tsteps; t++) {
#       for (i = 1; i <= n-2; i++)
#           for (j = 1; j <= n-2; j++)
#               B[i*n+j] = 0.2*(A[i*n+j] + A[i*n+j-1] + A[i*n+j+1]
#                               + A[(i+1)*n+j] + A[(i-1)*n+j]);
#       for (i = 1; i <= n-2; i++)
#           for (j = 1; j <= n-2; j++)
#               A[i*n+j] = 0.2*(B[i*n+j] + B[i*n+j-1] + B[i*n+j+1]
#                               + B[(i+1)*n+j] + B[(i-1)*n+j]);
#   }
#
# System V AMD64 ABI:  rdi = tsteps, rsi = n, rdx = A, rcx = B
# GNU assembler, AT&T syntax.  Leaf function (no external calls).
# Uses AVX (256-bit, no AVX-512).  Requires n >= 3, tsteps >= 1.
#
# Register map:
#   rdi: time-step counter          rsi: n (kept)
#   rdx/rcx: current SRC/DST bases (swapped between the two half steps)
#   r15: row stride in bytes (8*n)  r8: vectors per row ((n-2)>>2)
#   r9: scalar remainder ((n-2)&3)  r10: rows left in this half step
#   r11: byte offset within row     rax: inner loop counter
#   r14: half-step parity (0/1)
#   rbp: SRC row i-1   rbx: SRC row i   r12: SRC row i+1   r13: DST row i
#   ymm15: 0.2 broadcast   ymm0/xmm0: scratch
# =============================================================================

    .text
    .globl  jacobi2d
    .type   jacobi2d, @function
    .p2align 4
jacobi2d:
    endbr64
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    test    %rdi, %rdi
    jz      .Ldone                  # (defensive) tsteps == 0: nothing to do

    # ---- derived loop constants ----
    mov     %rsi, %r15              # r15 = 8*n : row stride in bytes
    shl     $3, %r15

    lea     -2(%rsi), %rax          # rax = m = n-2 : number of interior cols/rows
    mov     %rax, %r8
    shr     $2, %r8                 # r8 = m >> 2 : full 4-double vectors per row
    and     $3, %rax
    mov     %rax, %r9               # r9 = m & 3  : scalar remainder per row

    # ---- ymm15 = 0.2 in all four lanes ----
    movabs  $0x3FC999999999999A, %rax
    vmovq   %rax, %xmm15
    vunpcklpd %xmm15, %xmm15, %xmm15          # xmm15 = [0.2, 0.2]
    vinsertf128 $1, %xmm15, %ymm15, %ymm15    # ymm15 = [0.2, 0.2, 0.2, 0.2]

    xor     %r14d, %r14d            # parity: 0 -> first half step is next

.Ltime:
    # ------------------------------------------------------------------
    # One half step: DST[i][j] = 0.2*(SRC[i][j] + SRC[i][j-1] + SRC[i][j+1]
    #                                  + SRC[i-1][j] + SRC[i+1][j])
    # SRC = %rdx, DST = %rcx (roles are swapped between the two half steps;
    # both arrays keep their borders - only interior columns/rows are read
    # around and written).
    # ------------------------------------------------------------------
    mov     %rdx, %rbp              # SRC row 0   (i-1 row for i = 1)
    lea     (%rdx,%r15), %rbx       # SRC row 1
    lea     (%rdx,%r15,2), %r12     # SRC row 2
    lea     (%rcx,%r15), %r13       # DST row 1
    mov     %rsi, %r10
    sub     $2, %r10                # number of rows to update = n-2

.Lrow:
    mov     $8, %r11                # byte offset of first interior column (j = 1)
    mov     %r8, %rax
    test    %rax, %rax
    jz      .Lno_vec
.Lvec:
    vmovupd (%rbx,%r11), %ymm0              # A[i][j .. j+3]
    vaddpd  -8(%rbx,%r11), %ymm0, %ymm0     # + A[i][j-1 .. j+2]  (left)
    vaddpd  8(%rbx,%r11), %ymm0, %ymm0      # + A[i][j+1 .. j+4]  (right)
    vaddpd  (%r12,%r11), %ymm0, %ymm0       # + A[i+1][j .. j+3]  (below)
    vaddpd  (%rbp,%r11), %ymm0, %ymm0       # + A[i-1][j .. j+3]  (above)
    vmulpd  %ymm15, %ymm0, %ymm0            # * 0.2
    vmovupd %ymm0, (%r13,%r11)              # DST[i][j .. j+3]
    add     $32, %r11
    dec     %rax
    jnz     .Lvec
.Lno_vec:
    mov     %r9, %rax
    test    %rax, %rax
    jz      .Lno_scl
.Lscl:
    movsd   (%rbx,%r11), %xmm0
    addsd   -8(%rbx,%r11), %xmm0
    addsd   8(%rbx,%r11), %xmm0
    addsd   (%r12,%r11), %xmm0
    addsd   (%rbp,%r11), %xmm0
    mulsd   %xmm15, %xmm0
    movsd   %xmm0, (%r13,%r11)
    add     $8, %r11
    dec     %rax
    jnz     .Lscl
.Lno_scl:
    add     %r15, %rbp              # advance every row pointer by one row
    add     %r15, %rbx
    add     %r15, %r12
    add     %r15, %r13
    dec     %r10
    jnz     .Lrow

    # Second half step with SRC/DST roles swapped, then the time step is done.
    xchg    %rdx, %rcx
    xor     $1, %r14
    jnz     .Ltime

    dec     %rdi
    jnz     .Ltime

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size   jacobi2d, .-jacobi2d

    .section .note.GNU-stack,"",@progbits
