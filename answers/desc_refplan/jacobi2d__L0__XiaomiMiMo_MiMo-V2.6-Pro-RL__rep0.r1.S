#
# void jacobi2d(long tsteps, long n, double *A, double *B)
#
# Registers:
#   rdi = remaining half-steps (2 * tsteps)
#   rsi = n - 1 (called m below)
#   rdx = source matrix of the current half-step
#   rcx = destination matrix of the current half-step
#   r8  = row index i
#   r9  = column index j
#   rax = end of the vector part, 1 + ((n-2) & -4)
#   r10 = source row i, rbx = source row i-1, r12 = source row i+1
#   r11 = destination row i
#   ymm15 / xmm15 = 0.2
#

        .text
        .globl jacobi2d
        .type jacobi2d, @function
jacobi2d:
        push    %rbx
        push    %r12

        test    %rdi, %rdi              # tsteps must be > 0
        jle     .Ldone

        vbroadcastsd .Lhalf(%rip), %ymm15

        lea     -1(%rsi), %rsi          # rsi = n - 1
        lea     -1(%rsi), %rax          # rax = n - 2
        and     $-4, %rax
        add     $1, %rax                # rax = 1 + ((n - 2) & -4)

        add     %rdi, %rdi              # half-steps = 2 * tsteps

.Lhalfstep:
        # row pointers for i = 1 (row step is 8*n = 8*(n-1) + 8)
        lea     8(%rdx,%rsi,8), %r10    # source row 1
        mov     %rdx, %rbx              # source row 0
        lea     8(%r10,%rsi,8), %r12    # source row 2 = row 1 + 8*n
        lea     8(%rcx,%rsi,8), %r11    # destination row 1
        mov     $1, %r8                 # i = 1

.Lrow:
        cmp     %rsi, %r8               # while (i < n - 1)
        jae     .Lendhalf

        mov     $1, %r9                 # j = 1
        cmp     %rax, %r9
        jae     .Lscal                  # no vector part

.Lvec:
        vmovupd (%r10,%r9,8), %ymm0             # A[i*n + j]
        vmovupd -8(%r10,%r9,8), %ymm1           # A[i*n + j - 1]
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd 8(%r10,%r9,8), %ymm2            # A[i*n + j + 1]
        vaddpd  %ymm2, %ymm0, %ymm0
        vmovupd (%r12,%r9,8), %ymm1             # A[(i+1)*n + j]
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd (%rbx,%r9,8), %ymm2             # A[(i-1)*n + j]
        vaddpd  %ymm2, %ymm0, %ymm0
        vmulpd  %ymm15, %ymm0, %ymm0
        vmovupd %ymm0, (%r11,%r9,8)             # B[i*n + j]
        add     $4, %r9
        cmp     %rax, %r9
        jb      .Lvec

.Lscal:
        cmp     %rsi, %r9               # while (j < n - 1)
        jae     .Lnextrow

        movsd   (%r10,%r9,8), %xmm0             # A[i*n + j]
        movsd   -8(%r10,%r9,8), %xmm1           # A[i*n + j - 1]
        addsd   %xmm1, %xmm0
        movsd   8(%r10,%r9,8), %xmm1            # A[i*n + j + 1]
        addsd   %xmm1, %xmm0
        movsd   (%r12,%r9,8), %xmm1             # A[(i+1)*n + j]
        addsd   %xmm1, %xmm0
        movsd   (%rbx,%r9,8), %xmm1             # A[(i-1)*n + j]
        addsd   %xmm1, %xmm0
        mulsd   %xmm15, %xmm0
        movsd   %xmm0, (%r11,%r9,8)             # B[i*n + j]
        inc     %r9
        jmp     .Lscal

.Lnextrow:
        lea     8(%r10,%rsi,8), %r10
        lea     8(%rbx,%rsi,8), %rbx
        lea     8(%r12,%rsi,8), %r12
        lea     8(%r11,%rsi,8), %r11
        inc     %r8
        jmp     .Lrow

.Lendhalf:
        # swap source and destination (r11 is no longer needed)
        mov     %rdx, %r11
        mov     %rcx, %rdx
        mov     %r11, %rcx
        dec     %rdi
        jnz     .Lhalfstep

.Ldone:
        vzeroupper
        pop     %r12
        pop     %rbx
        ret

        .size jacobi2d, .-jacobi2d

        .section .rodata
        .align 8
.Lhalf:
        .double 0.2
