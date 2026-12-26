# call-id: 012216
# ============================================================================
# void jacobi2d(long tsteps, long n, double *A, double *B)
#
# 5-point 2D Jacobi stencil.  Every timestep performs two half steps:
#   1) for 1 <= i,j <= n-2:
#        B[i,j] = 0.2*(A[i,j] + A[i,j-1] + A[i,j+1] + A[i+1,j] + A[i-1,j])
#   2) for 1 <= i,j <= n-2:
#        A[i,j] = 0.2*(B[i,j] + B[i,j-1] + B[i,j+1] + B[i+1,j] + B[i-1,j])
# Border rows/columns are never written.
#
# A single half-step kernel
#     dst[i,j] = 0.2*(src[i,j] + src[i,j-1] + src[i,j+1] + src[i+1,j] + src[i-1,j])
# is executed 2*tsteps times, exchanging the roles of A and B after every
# execution (A->B, then B->A = one full timestep).  The addition order
# matches the scalar expression exactly (center + left + right + down + up).
#
# The inner j loop is vectorized 4 lanes wide with AVX (256-bit); the
# horizontally shifted neighbors are read with unaligned loads.  The last
# 0..3 columns of each row are handled by a scalar remainder loop.  Row
# pointers (%r8/%r10/%r11) provide the vertical neighbors.
#
# Callee-saved registers used: %rbx (2*tsteps counter), %rbp (8*n stride),
# %r13 (n), %r14 (current source), %r15 (current destination).
# Loop-invariant constants: %ymm5 = 0.2, %rdx = last byte offset where a full
# 32-byte vector starts inside the interior, %rcx = exclusive end offset.
# ============================================================================

        .section .rodata
        .p2align 4
.LC02:  .double 0.2

        .text
        .p2align 4
        .globl  jacobi2d
        .type   jacobi2d, @function
jacobi2d:
        # %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
        push    %rbx
        push    %rbp
        push    %r13
        push    %r14
        push    %r15

        mov     %rsi, %r13              # r13 = n
        mov     %rdx, %r14              # r14 = A (source of the first half step)
        mov     %rcx, %r15              # r15 = B (destination of the first half step)
        mov     %rdi, %rbx              # 2*tsteps half steps in total
        add     %rbx, %rbx
        imul    $8, %r13, %rbp          # rbp = 8*n = row stride in bytes

        lea     -40(%rbp), %rdx         # last byte offset where a 4-lane vector
                                        # starts fully inside the interior columns
                                        # (may be < 8: no vector iterations then)
        lea     -8(%rbp), %rcx          # exclusive end offset of interior columns
        test    %rbx, %rbx
        je      .Ldone                  # tsteps == 0 (defensive, spec: >= 1)
        cmp     $3, %r13
        jl      .Ldone                  # n < 3 (defensive, spec: >= 3)

        vbroadcastsd .LC02(%rip), %ymm5     # ymm5 = 0.2 in all lanes

.Lhalf_loop:
        # ---- one half step: dst(%r15)[i,j] = 0.2 * stencil5(src(%r14)) ----
        mov     %r13, %rsi
        sub     $2, %rsi                # rsi = number of interior rows (n-2)
        lea     (%r14,%rbp,1), %r8      # r8 = src row i = 1
        lea     (%r15,%rbp,1), %r9      # r9 = dst row i = 1
.Lrow_loop:
        mov     %r8, %r10
        sub     %rbp, %r10              # r10 = src row i-1 (up neighbor)
        mov     %r8, %r11
        add     %rbp, %r11              # r11 = src row i+1 (down neighbor)
        mov     $8, %rax                # rax = byte offset of interior column j=1
        cmp     %rdx, %rax
        jg      .Ltail                  # row interior too narrow for a vector

.Lvec_loop:
        vmovupd (%r8,%rax,1), %ymm0     # center: src[i][j..j+3]
        vmovupd -8(%r8,%rax,1), %ymm1   # left:   src[i][j-1..j+2]
        vmovupd 8(%r8,%rax,1), %ymm2    # right:  src[i][j+1..j+4]
        vmovupd (%r11,%rax,1), %ymm3    # down:   src[i+1][j..j+3]
        vmovupd (%r10,%rax,1), %ymm4    # up:     src[i-1][j..j+3]
        vaddpd  %ymm1, %ymm0, %ymm6     # center + left
        vaddpd  %ymm2, %ymm6, %ymm6     #        + right
        vaddpd  %ymm3, %ymm6, %ymm6     #        + down (i+1)
        vaddpd  %ymm4, %ymm6, %ymm6     #        + up   (i-1)
        vmulpd  %ymm5, %ymm6, %ymm6     #        * 0.2
        vmovupd %ymm6, (%r9,%rax,1)
        add     $32, %rax
        cmp     %rdx, %rax
        jle     .Lvec_loop

.Ltail:
        cmp     %rcx, %rax
        jge     .Lrow_done              # no interior column left
        vmovsd  (%r8,%rax,1), %xmm0     # center
        vmovsd  -8(%r8,%rax,1), %xmm1   # left
        vmovsd  8(%r8,%rax,1), %xmm2    # right
        vmovsd  (%r11,%rax,1), %xmm3    # down
        vmovsd  (%r10,%rax,1), %xmm4    # up
        vaddsd  %xmm1, %xmm0, %xmm0
        vaddsd  %xmm2, %xmm0, %xmm0
        vaddsd  %xmm3, %xmm0, %xmm0
        vaddsd  %xmm4, %xmm0, %xmm0
        vmulsd  %xmm5, %xmm0, %xmm0
        vmovsd  %xmm0, (%r9,%rax,1)
        add     $8, %rax
        jmp     .Ltail

.Lrow_done:
        add     %rbp, %r8               # advance to the next interior row
        add     %rbp, %r9
        dec     %rsi
        jnz     .Lrow_loop
        # half step finished: exchange A and B so that the next half step
        # computes A <- stencil(B); two half steps make one timestep
        xchg    %r14, %r15
        dec     %rbx
        jnz     .Lhalf_loop

.Ldone:
        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %rbp
        pop     %rbx
        ret

        .size   jacobi2d, .-jacobi2d
