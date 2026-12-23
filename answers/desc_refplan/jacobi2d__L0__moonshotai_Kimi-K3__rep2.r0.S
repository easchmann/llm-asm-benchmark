    .text
    .globl  jacobi2d
    .type   jacobi2d, @function

# void jacobi2d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Each time step is two half-steps with identical stencil code:
#   B = stencil(A), then A = stencil(B).
# The whole run is treated as 2*tsteps half-steps, swapping the
# source/destination pointers after each one.  An even number of swaps
# leaves rdx = A and rcx = B at the end.
#
# Register use inside the loops:
#   rdi  half-step countdown          rsi  n
#   rdx  current source base          rcx  current destination base
#   r10  source row i                 rbx  source row i-1
#   r12  source row i+1               r11  destination row i
#   r8   interior-row countdown (n-2) r9   column index j
#   rax  vector end bound / 8n stride scratch
#   ymm15 (and xmm15) = 0.2 broadcast

jacobi2d:
    push    %rbx
    push    %r12

    add     %rdi, %rdi                      # half-steps = 2 * tsteps
    vbroadcastsd .LC0(%rip), %ymm15         # 0.2 in all lanes

.Lhalfstep:
    # set the four row pointers to start at row i = 1
    lea     (%rdx,%rsi,8), %r10             # src + n   -> source row i
    mov     %rdx, %rbx                      # src       -> source row i-1
    lea     (%r10,%rsi,8), %r12             # src + 2n  -> source row i+1
    lea     (%rcx,%rsi,8), %r11             # dst + n   -> destination row i
    lea     -2(%rsi), %r8                   # rows to process: n-2

.Lrow:
    # vector part end bound: j = 1 + ((n-2) & -4)
    lea     -2(%rsi), %rax
    and     $-4, %rax
    add     $1, %rax
    mov     $1, %r9d                        # j = 1

.Lvec:
    cmp     %rax, %r9
    jae     .Lvecdone
    vmovupd (%r10,%r9,8), %ymm0             # centre  (row i, col j..j+3)
    vaddpd  -8(%r10,%r9,8), %ymm0, %ymm0    # + left  (col j-1..j+2)
    vaddpd  8(%r10,%r9,8), %ymm0, %ymm0     # + right (col j+1..j+4)
    vaddpd  (%r12,%r9,8), %ymm0, %ymm0      # + row i+1
    vaddpd  (%rbx,%r9,8), %ymm0, %ymm0      # + row i-1
    vmulpd  %ymm15, %ymm0, %ymm0            # * 0.2
    vmovupd %ymm0, (%r11,%r9,8)             # store to destination row i
    add     $4, %r9
    jmp     .Lvec
.Lvecdone:

    # scalar remainder: j while j < n-1
    lea     -1(%rsi), %rax
.Lscalar:
    cmp     %rax, %r9
    jae     .Lrowdone
    vmovsd  (%r10,%r9,8), %xmm0             # centre
    vaddsd  -8(%r10,%r9,8), %xmm0, %xmm0    # + left
    vaddsd  8(%r10,%r9,8), %xmm0, %xmm0     # + right
    vaddsd  (%r12,%r9,8), %xmm0, %xmm0      # + row i+1
    vaddsd  (%rbx,%r9,8), %xmm0, %xmm0      # + row i-1
    vmulsd  %xmm15, %xmm0, %xmm0            # * 0.2
    vmovsd  %xmm0, (%r11,%r9,8)
    add     $1, %r9
    jmp     .Lscalar
.Lrowdone:

    # advance all four row pointers by one row (8*n bytes)
    lea     (,%rsi,8), %rax
    add     %rax, %r10
    add     %rax, %rbx
    add     %rax, %r12
    add     %rax, %r11
    dec     %r8
    jnz     .Lrow

    xchg    %rdx, %rcx                      # swap source and destination
    dec     %rdi
    jnz     .Lhalfstep

    pop     %r12
    pop     %rbx
    vzeroupper
    ret
    .size   jacobi2d, .-jacobi2d

    .section .rodata
    .align 8
.LC0:
    .double 0.2

    .section .note.GNU-stack,"",@progbits
