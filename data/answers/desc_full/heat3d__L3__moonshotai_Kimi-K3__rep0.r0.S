    .text

# ----------------------------------------------------------------------------
# void heat3d(long tsteps, long n, double *A, double *B)
#
#   rdi = tsteps, rsi = n, rdx = A, rcx = B      (System V AMD64 ABI)
#
# Each sweep computes, for every interior point:
#     dst = src + 0.125*(sum of three axial second differences)
#         = 0.125*(sum of the 6 face neighbours + 2*src)
# One "time step" = sweep A->B followed by sweep B->A, so the function runs
# 2*tsteps sweeps, alternating source and destination.  Boundaries are never
# written (hence never changed in either array).
#
# Register map inside the loops:
#   rdx = current src base      rcx = current dst base
#   r8  = 8*n   (j stride)      r9  = 8*n*n (i stride)
#   r15 = -8*n                  rsi = -8*n*n
#   r11 = n-2 (interior extent) r10 = sweeps remaining (2*tsteps)
#   r12 = i counter             r13 = j counter
#   rbx = src row pointer       rbp = dst row pointer   (element k = 0)
#   rdi = src k-pointer         rax = dst k-pointer
#   r14 = k loop counter
#   ymm7 = {0.125, 0.125, 0.125, 0.125}
# ----------------------------------------------------------------------------

.macro ST4                            # 4-wide stencil, src ctr=rdi, dst=rax
    vmovupd (%rdi,%r8,1),  %ymm0      # neighbour j+1
    vmovupd (%rdi,%r15,1), %ymm1      # neighbour j-1
    vmovupd (%rdi,%r9,1),  %ymm2      # neighbour i+1
    vmovupd (%rdi,%rsi,1), %ymm3      # neighbour i-1
    vmovupd -8(%rdi),      %ymm4      # neighbour k-1
    vmovupd 8(%rdi),       %ymm5      # neighbour k+1
    vmovupd (%rdi),        %ymm6      # center
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm6, %ymm6, %ymm6       # 2*center
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm6, %ymm0, %ymm0       # 6 neighbours + 2*center
    vmulpd  %ymm7, %ymm0, %ymm0       # * 0.125
    vmovupd %ymm0, (%rax)
.endm

.macro ST1                            # scalar version (only used for n < 6)
    vmovsd (%rdi,%r8,1),  %xmm0
    vmovsd (%rdi,%r15,1), %xmm1
    vmovsd (%rdi,%r9,1),  %xmm2
    vmovsd (%rdi,%rsi,1), %xmm3
    vmovsd -8(%rdi),      %xmm4
    vmovsd 8(%rdi),       %xmm5
    vmovsd (%rdi),        %xmm6
    vaddpd %xmm1, %xmm0, %xmm0
    vaddpd %xmm3, %xmm2, %xmm2
    vaddpd %xmm5, %xmm4, %xmm4
    vaddpd %xmm6, %xmm6, %xmm6
    vaddpd %xmm2, %xmm0, %xmm0
    vaddpd %xmm4, %xmm0, %xmm0
    vaddpd %xmm6, %xmm0, %xmm0
    vmulpd %xmm7, %xmm0, %xmm0
    vmovsd %xmm0, (%rax)
.endm

    .globl  heat3d
    .type   heat3d, @function
    .p2align 4
heat3d:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # ---- derived constants ----
    lea     0(,%rsi,8), %r8           # r8  = 8n
    mov     %rsi, %r9
    imul    %rsi, %r9                 # n^2
    lea     0(,%r9,8), %r9            # r9  = 8n^2
    lea     -2(%rsi), %r11            # r11 = n-2 (interior extent, >= 1)
    mov     %r8, %r15
    neg     %r15                      # r15 = -8n
    mov     %r9, %rsi
    neg     %rsi                      # rsi = -8n^2
    lea     (%rdi,%rdi,1), %r10       # r10 = 2*tsteps sweeps
    vbroadcastsd .Lc0125(%rip), %ymm7 # 0.125 in all lanes

.Lsweep:
    lea     (%r8,%r9,1), %rbx         # row (i=1, j=1), k=0
    add     %rdx, %rbx
    lea     (%r8,%r9,1), %rbp
    add     %rcx, %rbp
    mov     %r11, %r12                # i = 1 .. n-2
.Li_loop:
    mov     %r11, %r13                # j = 1 .. n-2
.Lj_loop:
    lea     8(%rbx), %rdi             # src center pointer, k = 1
    lea     8(%rbp), %rax             # dst center pointer, k = 1
    mov     %r11, %r14
    shr     $2, %r14                  # number of full 4-wide groups
    jz      .Lscalar                  # n-2 < 4: scalar path
.Lvec_loop:
    ST4
    add     $32, %rdi
    add     $32, %rax
    dec     %r14
    jnz     .Lvec_loop
    mov     %r11, %r14
    and     $3, %r14                  # leftover interior k values
    jz      .Lrow_done
    # Handle the r = (n-2)&3 tail k's with one overlapped 4-wide stencil
    # ending at k = n-2 (starts at k = n-5 >= 2 here).  Overwritten lanes
    # get recomputed with exactly the same values.
    lea     -40(%rbx,%r8,1), %rdi     # rbx + 8n - 40 = element k = n-5
    lea     -40(%rbp,%r8,1), %rax
    ST4
    jmp     .Lrow_done
.Lscalar:                             # reached only when n <= 5
    mov     %r11, %r14                # count = n-2 = 1..3
.Lscalar_loop:
    ST1
    add     $8, %rdi
    add     $8, %rax
    dec     %r14
    jnz     .Lscalar_loop
.Lrow_done:
    add     %r8, %rbx                 # advance to next j row
    add     %r8, %rbp
    dec     %r13
    jnz     .Lj_loop
    lea     (%rbx,%r8,2), %rbx        # (i, n-1) -> (i+1, 1): skip 2 rows
    lea     (%rbp,%r8,2), %rbp
    dec     %r12
    jnz     .Li_loop
    xchg    %rdx, %rcx                # swap source and destination
    dec     %r10
    jnz     .Lsweep

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size   heat3d, .-heat3d

    .section .rodata
    .align 8
.Lc0125:
    .quad   0x3FC0000000000000        # 0.125

    .section .note.GNU-stack,"",@progbits
