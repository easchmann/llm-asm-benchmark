# heat3d - 3D 7-point heat stencil, AVX vectorized along k (4 doubles/ymm).
# void heat3d(long tsteps, long n, double *A, double *B)
# GNU assembler, AT&T syntax, System V x86-64 Linux.
#
# Per timestep: phase 0 reads A writes B, phase 1 reads B writes A.
# Implemented as a single phase loop executed 2*tsteps times, swapping
# the source/destination base pointers after each phase.  After 2*t
# phases the pointer state is back to (src=A, dst=B), matching the C code.

    .text
    .globl heat3d
    .p2align 4
heat3d:
    # args: rdi = tsteps, rsi = n, rdx = A, rcx = B
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # ---- set up persistent values ----
    mov     %rdi, %rbx
    add     %rbx, %rbx              # rbx = 2*tsteps (one phase per count)
    mov     %rsi, %r12
    shl     $3, %r12                # r12 = 8*n          (row stride, bytes)
    mov     %r12, %r13
    imul    %rsi, %r13              # r13 = 8*n*n        (plane stride, bytes)
    mov     %rdx, %r14              # r14 = source array base (starts as A)
    mov     %rcx, %r15              # r15 = destination array base (starts as B)
    vbroadcastsd .Lconst125(%rip), %ymm15   # ymm15 = 0.125

 .Ltimestep:
    # ---------------------------------------------------------------
    # One stencil phase: read r14, write r15.  Two phases per timestep,
    # alternating arrays by swapping r14/r15 at the bottom of the loop.
    # ---------------------------------------------------------------

    # i-loop counter: i runs 1 .. n-2  => count = n-2 = (8n)/8 - 2
    mov     %r12, %r8
    shr     $3, %r8
    sub     $2, %r8
    test    %r8, %r8
    jz      .Lphase_done            # n <= 2: no interior, nothing written
    lea     (%r14,%r13), %rsi       # rsi = src plane base for i = 1
    lea     (%r15,%r13), %rdi       # rdi = dst plane base for i = 1

.Li_loop:
    # j-loop counter: n-2 (recompute per plane)
    mov     %r12, %r9
    shr     $3, %r9
    sub     $2, %r9
    jz      .L_i_done
    lea     (%rsi,%r12), %rax       # rax = src row base R for j = 1
    lea     (%rdi,%r12), %rdx       # rdx = dst row base D for j = 1

.Lj_loop:
    lea     8(%rax), %r11           # r11 = src pointer at element k = 1
    lea     8(%rdx), %rcx           # rcx = mirrored dst pointer

    # vector chunk count = floor((n-2)/4) = ((8n)-16) >> 5
    mov     %r12, %r10
    sub     $16, %r10
    shr     $5, %r10
    jz      .Lscalar_prep

.Lk_vec:
    vmovupd (%r11), %ymm0           # Ac        (lanes k .. k+3)
    vmovupd (%r11,%r13), %ymm1      # A[i+1][j][k..k+3]
    mov     %r11, %rbp
    sub     %r13, %rbp
    vmovupd (%rbp), %ymm2           # A[i-1][j][k..k+3]
    vmovupd (%r11,%r12), %ymm3      # A[i][j+1][k..k+3]
    mov     %r11, %rbp
    sub     %r12, %rbp
    vmovupd (%rbp), %ymm4           # A[i][j-1][k..k+3]
    vmovupd 8(%r11), %ymm5          # lanes k+1 .. k+4
    vmovupd -8(%r11), %ymm6         # lanes k-1 .. k+2

    vaddpd  %ymm0, %ymm0, %ymm7     # 2*Ac (exact, same as 2.0*Ac)
    vsubpd  %ymm7, %ymm1, %ymm1
    vaddpd  %ymm2, %ymm1, %ymm1
    vmulpd  %ymm15, %ymm1, %ymm1    # term_i = 0.125*((i+1) - 2c + (i-1))
    vsubpd  %ymm7, %ymm3, %ymm3
    vaddpd  %ymm4, %ymm3, %ymm3
    vmulpd  %ymm15, %ymm3, %ymm3    # term_j
    vsubpd  %ymm7, %ymm5, %ymm5
    vaddpd  %ymm6, %ymm5, %ymm5
    vmulpd  %ymm15, %ymm5, %ymm5    # term_k
    vaddpd  %ymm3, %ymm1, %ymm9     # term_i + term_j
    vaddpd  %ymm5, %ymm9, %ymm9     # + term_k
    vaddpd  %ymm0, %ymm9, %ymm9     # + Ac
    vmovupd %ymm9, (%rcx)
    add     $32, %r11
    add     $32, %rcx
    dec     %r10
    jnz     .Lk_vec

.Lscalar_prep:
    # scalar tail count = (n-2) & 3 = (((8n)-16) & 31) >> 3
    mov     %r12, %r10
    sub     $16, %r10
    and     $31, %r10
    shr     $3, %r10
    jz      .Lrow_done

.Lk_scal:
    # r11 points at element k (tail k runs after the vector chunks),
    # rcx is the mirrored destination pointer.
    vmovsd  (%r11), %xmm0           # Ac
    vmovsd  (%r11,%r13), %xmm1      # A[i+1]
    mov     %r11, %rbp
    sub     %r13, %rbp
    vmovsd  (%rbp), %xmm2           # A[i-1]
    vmovsd  (%r11,%r12), %xmm3      # A[j+1]
    mov     %r11, %rbp
    sub     %r12, %rbp
    vmovsd  (%rbp), %xmm4           # A[j-1]
    vmovsd  8(%r11), %xmm5          # A[k+1]
    vmovsd  -8(%r11), %xmm6         # A[k-1]

    vaddsd  %xmm0, %xmm0, %xmm7     # 2*Ac
    vsubsd  %xmm7, %xmm1, %xmm1
    vaddsd  %xmm2, %xmm1, %xmm1
    vmulsd  %xmm15, %xmm1, %xmm1    # term_i
    vsubsd  %xmm7, %xmm3, %xmm3
    vaddsd  %xmm4, %xmm3, %xmm3
    vmulsd  %xmm15, %xmm3, %xmm3    # term_j
    vsubsd  %xmm7, %xmm5, %xmm5
    vaddsd  %xmm6, %xmm5, %xmm5
    vmulsd  %xmm15, %xmm5, %xmm5    # term_k
    vaddsd  %xmm3, %xmm1, %xmm9     # term_i + term_j
    vaddsd  %xmm5, %xmm9, %xmm9     # + term_k
    vaddsd  %xmm0, %xmm9, %xmm9     # + Ac
    vmovsd  %xmm9, (%rcx)
    add     $8, %r11
    add     $8, %rcx
    dec     %r10
    jnz     .Lk_scal

.Lrow_done:
    add     %r12, %rax              # next src row (j+1)
    add     %r12, %rdx              # next dst row
    dec     %r9
    jnz     .Lj_loop

.L_i_done:
    add     %r13, %rsi              # next src plane (i+1)
    add     %r13, %rdi              # next dst plane
    dec     %r8
    jnz     .Li_loop

.Lphase_done:
    # swap source/destination: the next phase reads what this phase wrote
    mov     %r14, %rax
    mov     %r15, %r14
    mov     %rax, %r15
    dec     %rbx                    # one of 2*tsteps phases done
    jnz     .Ltimestep

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .section .rodata
    .p2align 4
.Lconst125:
    .quad   0x3fe0000000000000      # 0.125
