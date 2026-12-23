/* heat3d(long tsteps, long n, double *A, double *B)
 *
 * 7-point 3D stencil, two half-steps per time step:
 *   first A -> B, then B -> A  (i.e. 2*tsteps sweeps total).
 * Element (i,j,k) is at (i*n + j)*n + k; only 1 <= i,j,k <= n-2 are written.
 *
 * Per point:  dst = 0.25*centre + 0.125*(six neighbours)
 *           ( == centre + 0.125*Laplacian(centre) )
 *
 * Registers during the sweeps:
 *   rbx = n, r12 = remaining half-steps, r13 = source plane base,
 *   r14 = dest plane base, r15 = plane byte-stride (8*n*n),
 *   rbp = byte offset of the current centre row within a plane,
 *   rdx = remaining rows in the plane, rax = scratch / loop counters,
 *   r8 = centre (source), r9 = (i-1), r10 = (i+1), r11 = (j-1),
 *   rsi = (j+1), rdi = centre (destination).
 * After a row the pointers sit at k = n-1; the next row's k = 1 is only
 * 2 elements ahead, but here every row's pointers are recomputed from the
 * plane base and row offset, so no drift can accumulate.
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
    sub     $24, %rsp                    # (%rsp)=cur src, 8(%rsp)=cur dst,
                                         # 16(%rsp)=sweeps remaining

    lea     (%rdi,%rdi,1), %rax          # 2*tsteps half-step sweeps
    mov     %rax, 16(%rsp)
    mov     %rsi, %rbx                   # n
    mov     %rdx, (%rsp)                 # current source array
    mov     %rcx, 8(%rsp)                # current destination

    vbroadcastsd .Lc125(%rip), %ymm0     # 1/8
    vbroadcastsd .Lc25(%rip),  %ymm1     # 1/4

.Ltstep_loop:
    /* plane byte stride = 8*n*n */
    mov     %rbx, %r15
    imul    %r15, %r15
    shl     $3, %r15

    /* plane base pointers (i = 1) */
    mov     (%rsp), %rax
    lea     (%rax,%r15,1), %r13          # source plane base
    mov     8(%rsp), %rax
    lea     (%rax,%r15,1), %r14          # destination plane base

    lea     -2(%rbx), %r12               # plane loop counter (n-2)

.Li_loop:
    lea     -2(%rbx), %rdx               # row loop counter (n-2)
    mov     %rbx, %rbp
    shl     $3, %rbp
    add     $8, %rbp                     # row offset of (j=1,k=1): 8*n+8

.Lj_loop:
    /* build the six row pointers from plane base + row offset */
    lea     (%r13,%rbp,1), %r8           # centre, source
    mov     %r8, %r9
    mov     %r8, %r10
    mov     %r8, %r11
    mov     %r8, %rsi
    sub     %r15, %r9                    # plane i-1
    add     %r15, %r10                   # plane i+1
    mov     %rbx, %rax
    shl     $3, %rax                     # row byte stride = 8*n
    sub     %rax, %r11                   # row j-1
    add     %rax, %rsi                   # row j+1
    lea     (%r14,%rbp,1), %rdi          # centre, destination

    /* vector part: (n-2)/4 groups of 4 */
    lea     -2(%rbx), %rax
    shr     $2, %rax
    test    %rax, %rax
    je      .Ltail

.Lvec_loop:
    vmovupd  -8(%r8), %ymm2               # k-1
    vaddpd    8(%r8), %ymm2, %ymm2        # k+1
    vaddpd   (%r9),  %ymm2, %ymm2         # i-1
    vaddpd   (%r10), %ymm2, %ymm2         # i+1
    vaddpd   (%r11), %ymm2, %ymm2         # j-1
    vaddpd   (%rsi), %ymm2, %ymm2         # j+1
    vmulpd    %ymm0,  %ymm2, %ymm2        # * 0.125
    vmovupd  (%r8),  %ymm3                # centre
    vmulpd    %ymm1,  %ymm3, %ymm3        # * 0.25
    vaddpd    %ymm3,  %ymm2, %ymm2
    vmovupd   %ymm2,  (%rdi)
    add     $32, %r8
    add     $32, %r9
    add     $32, %r10
    add     $32, %r11
    add     $32, %rsi
    add     $32, %rdi
    dec     %rax
    jnz     .Lvec_loop

.Ltail:
    /* remaining (n-2) & 3 points, scalar */
    lea     -2(%rbx), %rax
    and     $3, %rax
    jz      .Lrow_done
.Lksc_loop:
    vmovsd  -8(%r8), %xmm2
    vaddsd   8(%r8), %xmm2, %xmm2
    vaddsd  (%r9),  %xmm2, %xmm2
    vaddsd  (%r10), %xmm2, %xmm2
    vaddsd  (%r11), %xmm2, %xmm2
    vaddsd  (%rsi), %xmm2, %xmm2
    vmulsd   %xmm0,  %xmm2, %xmm2
    vmovsd  (%r8),  %xmm3
    vmulsd   %xmm1,  %xmm3, %xmm3
    vaddsd   %xmm3,  %xmm2, %xmm2
    vmovsd  %xmm2,  (%rdi)
    add     $8, %r8
    add     $8, %r9
    add     $8, %r10
    add     $8, %r11
    add     $8, %rsi
    add     $8, %rdi
    dec     %rax
    jnz     .Lksc_loop

.Lrow_done:
    /* next row (j+1): row offset += 8*n bytes */
    mov     %rbx, %rax
    shl     $3, %rax
    add     %rax, %rbp
    dec     %rdx
    jnz     .Lj_loop

    /* next plane (i+1): plane base pointers += plane stride */
    add     %r15, %r13
    add     %r15, %r14
    dec     %r12
    jnz     .Li_loop

    /* swap source and destination for the next half step */
    mov     (%rsp), %rax
    mov     8(%rsp), %rcx
    mov     %rcx, (%rsp)
    mov     %rax, 8(%rsp)
    decq    16(%rsp)
    jnz     .Ltstep_loop

    vzeroupper
    add     $24, %rsp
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
