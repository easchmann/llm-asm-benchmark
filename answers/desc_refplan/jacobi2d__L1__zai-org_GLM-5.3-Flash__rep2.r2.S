# jacobi2d(long tsteps, long n, double *A, double *B)
# GNU assembler, AT&T syntax, x86-64 System V.
# Uses AVX (256-bit). Only interior elements 1 <= i,j <= n-2 are written.
#
# Fix over previous version: the row stride in bytes must be 8*n, but the
# previous code computed rbp = rsi + rsi*4 = 5*n ("lea (%rsi,%rsi,4)").
# This is now "lea (,%rsi,8), %rbp", giving the correct 8*n byte stride.

    .text
    .globl  jacobi2d
    .type   jacobi2d, @function
    .p2align 4
jacobi2d:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    lea     (,%rsi,8), %rbp             # rbp = 8*n  (row stride in bytes)
    lea     -1(%rsi), %r13              # r13 = n-1  (last valid column/row index bound)
    mov     %rsi, %rax
    sub     $2, %rax                    # n-2 interior elements per row
    and     $-4, %rax
    lea     1(%rax), %rax               # rax = 1 + ((n-2) & ~3) : exclusive end of vector part
    add     %rdi, %rdi                  # rdi = 2*tsteps half-steps

    vmovddup .Ltwofifths(%rip), %ymm15  # ymm15 = 0.2 in all lanes

.Lhalfstep:
    # Source = rdx, destination = rcx for this half-step.
    # Row pointers: rbx = src row i-1, r10 = src row i, r12 = src row i+1, r11 = dst row i.
    mov     %rdx, %rbx                  # src row 0
    lea     (%rdx,%rbp), %r10           # src row 1
    lea     (%rdx,%rbp,2), %r12         # src row 2
    lea     (%rcx,%rbp), %r11           # dst row 1
    mov     $1, %r8                     # r8 = row index i

.Lrow:
    mov     $1, %r9                     # r9 = column index j

.Lvec:
    cmp     %rax, %r9
    jae     .Lvec_done
    vmovupd (%r10,%r9,8), %ymm0         # centre  A[i][j]
    vaddpd  -8(%r10,%r9,8), %ymm0, %ymm0  # + A[i][j-1]
    vaddpd  8(%r10,%r9,8), %ymm0, %ymm0   # + A[i][j+1]
    vaddpd  (%r12,%r9,8), %ymm0, %ymm0    # + A[i+1][j]
    vaddpd  (%rbx,%r9,8), %ymm0, %ymm0    # + A[i-1][j]
    vmulpd  %ymm15, %ymm0, %ymm0        # * 0.2
    vmovupd %ymm0, (%r11,%r9,8)
    add     $4, %r9
    jmp     .Lvec

.Lvec_done:
.Lscalar:
    cmp     %r13, %r9                   # while j < n-1  (j <= n-2)
    jae     .Lscalar_done
    vmovsd  (%r10,%r9,8), %xmm0         # centre  A[i][j]
    vaddsd  -8(%r10,%r9,8), %xmm0, %xmm0  # + A[i][j-1]
    vaddsd  8(%r10,%r9,8), %xmm0, %xmm0   # + A[i][j+1]
    vaddsd  (%r12,%r9,8), %xmm0, %xmm0    # + A[i+1][j]
    vaddsd  (%rbx,%r9,8), %xmm0, %xmm0    # + A[i-1][j]
    vmulsd  %xmm15, %xmm0, %xmm0        # * 0.2
    vmovsd  %xmm0, (%r11,%r9,8)
    inc     %r9
    jmp     .Lscalar

.Lscalar_done:
    add     %rbp, %rbx                  # advance all four row pointers
    add     %rbp, %r10
    add     %rbp, %r11
    add     %rbp, %r12
    inc     %r8
    cmp     %r13, %r8                   # while i < n-1  (i <= n-2)
    jl      .Lrow

    xchg    %rdx, %rcx                  # swap source and destination for next half-step
    dec     %rdi
    jnz     .Lhalfstep

    vzeroupper
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size jacobi2d, .-jacobi2d

    .section .rodata
    .align 32
.Ltwofifths:
    .quad 0x3FC999999999999A, 0x3FC999999999999A
    .quad 0x3FC999999999999A, 0x3FC999999999999A   # 0.2 x 4 (vmovddup uses the lowest qword)
