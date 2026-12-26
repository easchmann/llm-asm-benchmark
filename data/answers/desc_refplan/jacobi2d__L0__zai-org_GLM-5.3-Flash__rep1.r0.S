    .text
    .globl  jacobi2d
    .type   jacobi2d, @function

# void jacobi2d(long tsteps, long n, double *A, double *B)
#
# System V registers on entry:
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Internal register assignment:
#   rdi = remaining half-step count (2 * tsteps)
#   rsi = n
#   rdx / rcx = current source / destination base, swapped per half-step
#   rbx  = source row i-1     (callee-saved)
#   r10  = source row i
#   r12  = source row i+1     (callee-saved)
#   r11  = destination row i
#   r8   = remaining row count (n - 2)
#   r9   = column index j
#   rax  = loop limit (end of vector part, or n-1 for scalar part)
#   ymm15 = 0.2 broadcast
#   ymm0, ymm1 = temporaries

jacobi2d:
    push    %rbx
    push    %r12

    lea     (%rdi,%rdi), %rdi          # 2 * tsteps half-steps

    vbroadcastsd .LC0(%rip), %ymm15    # 0.2 in all lanes

.Lhalf:
    # Row pointers for i = 1:
    #   rbx = src row 0, r10 = src row 1, r12 = src row 2, r11 = dst row 1
    mov     %rdx, %rbx                 # src row i-1
    lea     (%rdx,%rsi,8), %r10        # src row i
    lea     (%r10,%rsi,8), %r12        # src row i+1
    lea     (%rcx,%rsi,8), %r11        # dst row i

    mov     %rsi, %r8                  # number of interior rows: n - 2
    sub     $2, %r8

.Lrow:
    # rax = 1 + ((n - 2) & -4): first j not handled by the vector part
    lea     -2(%rsi), %rax
    and     $-4, %rax
    lea     1(%rax), %rax

    mov     $1, %r9                    # j = 1

.Lvecloop:
    cmp     %rax, %r9                  # j < vector end?
    jae     .Lscainit

    vmovupd (%r10,%r9,8), %ymm0        # centre: A[i][j .. j+3]
    vmovupd -8(%r10,%r9,8), %ymm1      # left:   A[i][j-1 .. j+2]
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd 8(%r10,%r9,8), %ymm1       # right:  A[i][j+1 .. j+4]
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%r12,%r9,8), %ymm1        # below:  A[i+1][j .. j+3]
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%rbx,%r9,8), %ymm1        # above:  A[i-1][j .. j+3]
    vaddpd  %ymm1, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0       # * 0.2
    vmovupd %ymm0, (%r11,%r9,8)        # B/dest[i][j .. j+3]

    add     $4, %r9
    jmp     .Lvecloop

.Lscainit:
    lea     -1(%rsi), %rax             # scalar limit: n - 1

.Lscalloop:
    cmp     %rax, %r9                  # j < n - 1?
    jae     .Lrowend

    vmovsd  (%r10,%r9,8), %xmm0        # centre
    vaddsd  -8(%r10,%r9,8), %xmm0, %xmm0   # left
    vaddsd  8(%r10,%r9,8), %xmm0, %xmm0    # right
    vaddsd  (%r12,%r9,8), %xmm0, %xmm0     # below
    vaddsd  (%rbx,%r9,8), %xmm0, %xmm0     # above
    vmulsd  %xmm15, %xmm0, %xmm0       # * 0.2
    vmovsd  %xmm0, (%r11,%r9,8)

    inc     %r9
    jmp     .Lscalloop

.Lrowend:
    lea     (%r10,%rsi,8), %r10        # advance all four row pointers
    lea     (%rbx,%rsi,8), %rbx
    lea     (%r12,%rsi,8), %r12
    lea     (%r11,%rsi,8), %r11

    dec     %r8
    jnz     .Lrow

    xchg    %rdx, %rcx                 # swap source and destination
    dec     %rdi
    jnz     .Lhalf

    pop     %r12
    pop     %rbx
    vzeroupper
    ret

    .size   jacobi2d, .-jacobi2d

    .section .rodata
    .align 8
.LC0:
    .quad 0x3FC999999999999A           # 0.2 as a double
