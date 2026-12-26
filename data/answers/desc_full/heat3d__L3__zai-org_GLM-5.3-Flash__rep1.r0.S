/* heat3d(long tsteps, long n, double *A, double *B)
 *
 * 7-point 3D stencil, two half-steps per time step:
 *   first  A -> B using the stencil, then B -> A.
 * Element (i,j,k) is at (i*n + j)*n + k; only 1 <= i,j,k <= n-2 are written.
 *
 * Per point:  B = 0.25*A[c] + 0.125*(six neighbours)   ( == A + 0.125*Lap(A) )
 *
 * Registers during the sweep:
 *   rbx = n, rbp = plane counter, r12 = time-step counter,
 *   r8 = centre ptr, r9 = (i-1), r10 = (i+1), r11 = (j-1), rsi = (j+1),
 *   rdi = destination, r15 = vector counter (rax/r13/r14/r15 scratch)
 */

    .text
    .globl heat3d
    .type heat3d, @function

heat3d:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r12                   # tsteps
    mov     %rsi, %rbx                   # n

    vbroadcastsd .Lc125(%rip), %ymm0       # 1/8
    vbroadcastsd .Lc25(%rip),  %ymm1       # 1/4

.Ltstep_loop:
    /* number of full 4-double vectors per interior row: (n-2)/4 */
    lea     -2(%rbx), %r14
    shr     $2, %r14

    /* plane stride  = 8*n*n bytes ; row stride = 8*n bytes */
    mov     %rbx, %rax
    imul    %rax, %rax
    shl     $3, %rax                     # rax = plane stride
    mov     %rbx, %r13
    shl     $3, %r13                     # r13 = row stride

    /* pointers to the centre element (i=1, j=1, k=1) of each stencil row */
    lea     (%rdx,%rax,1), %r8           # r8  = row (i, j), then +8 below
    lea     (%r8,%r13,1), %r8
    add     $8, %r8                      # r8  = centre of source row
    mov     %r8, %r9
    sub     %rax, %r9                    # r9  = centre of row (i-1, j)
    lea     (%r8,%rax,1), %r10           # r10 = centre of row (i+1, j)
    mov     %r8, %r11
    sub     %r13, %r11                   # r11 = centre of row (i, j-1)
    lea     (%r8,%r13,1), %rsi           # rsi = centre of row (i, j+1)
    mov     %r8, %rdi
    sub     %rdx, %rdi
    add     %rcx, %rdi                   # rdi = same position in destination

    lea     -2(%rbx), %rax
    mov     %rax, %rbp                   # plane-loop counter (n-2)

.Li_loop:
    lea     -2(%rbx), %r13               # row-loop counter (n-2)
.Lj_loop:
    mov     %r14, %r15
    test    %r14, %r14
    je      .Ltail

.Lvec_loop:
    vmovupd  -8(%r8), %ymm2               # neighbours at k-1
    vaddpd    8(%r8), %ymm2, %ymm2        # + k+1
    vaddpd    (%r9),  %ymm2, %ymm2        # + (i-1)
    vaddpd    (%r10), %ymm2, %ymm2        # + (i+1)
    vaddpd    (%r11), %ymm2, %ymm2        # + (j-1)
    vaddpd    (%rsi), %ymm2, %ymm2        # + (j+1)
    vmulpd    %ymm0,  %ymm2, %ymm2        # sum * 0.125
    vmovupd   (%r8),  %ymm3               # centre
    vmulpd    %ymm1,  %ymm3, %ymm3        # centre * 0.25
    vaddpd    %ymm3,  %ymm2, %ymm2        # result
    vmovupd   %ymm2,  (%rdi)
    add     $32, %r8
    add     $32, %r9
    add     $32, %r10
    add     $32, %r11
    add     $32, %rsi
    add     $32, %rdi
    dec     %r15
    jnz     .Lvec_loop

.Ltail:
    /* remaining (n-2) & 3 points, scalar */
    mov     %rbx, %rax
    add     $2, %rax
    and     $3, %rax
    jz      .Lrow_done
.Lksc_loop:
    vmovsd  -8(%r8), %xmm2
    vaddsd   8(%r8), %xmm2, %xmm2
    vaddsd   (%r9),  %xmm2, %xmm2
    vaddsd   (%r10), %xmm2, %xmm2
    vaddsd   (%r11), %xmm2, %xmm2
    vaddsd   (%rsi), %xmm2, %xmm2
    vmulsd   %xmm0,  %xmm2, %xmm2
    vmovsd   (%r8),  %xmm3
    vmulsd   %xmm1,  %xmm3, %xmm3
    vaddsd   %xmm3,  %xmm2, %xmm2
    vmovsd   %xmm2,  (%rdi)
    add     $8, %r8
    add     $8, %r9
    add     $8, %r10
    add     $8, %r11
    add     $8, %rsi
    add     $8, %rdi
    dec     %rax
    jnz     .Lksc_loop

.Lrow_done:
    /* advance the six pointers to the next j row */
    lea     (%r8,%rbx,8),  %r8
    lea     (%r9,%rbx,8),  %r9
    lea     (%r10,%rbx,8), %r10
    lea     (%r11,%rbx,8), %r11
    lea     (%rsi,%rbx,8), %rsi
    lea     (%rdi,%rbx,8), %rdi
    dec     %r13
    jnz     .Lj_loop

    /* advance the six pointers to plane i+1 : + 2*8*n bytes */
    mov     %rbx, %rax
    shl     $4, %rax
    add     %rax, %r8
    add     %rax, %r9
    add     %rax, %r10
    add     %rax, %r11
    add     %rax, %rsi
    add     %rax, %rdi
    dec     %rbp
    jnz     .Li_loop

    /* swap source and destination for the second half step */
    mov     %rdx, %rax
    mov     %rcx, %rdx
    mov     %rax, %rcx
    dec     %r12
    jnz     .Ltstep_loop

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
.size heat3d, .-heat3d

    .section .rodata
    .align 8
.Lc125:
    .double 0.125
.Lc25:
    .double 0.25
