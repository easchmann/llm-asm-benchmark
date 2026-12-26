# void jacobi2d(long tsteps, long n, double *A, double *B)
# GNU assembler, AT&T syntax, x86-64 System V.
#
# For each timestep, compute B <- stencil(A), then A <- stencil(B),
# exactly as in the reference loop nest.  An internal kernel reads from
# the matrix pointed to by %r12 and writes to the matrix pointed to by
# %r13; the two pointers are swapped between the two halves of each
# timestep.
#
# Interior elements 1 <= i, j <= n-2 are updated; borders untouched.
# Vectorized with AVX (4 doubles per iteration), with a scalar tail.

    .text
    .globl  jacobi2d
    .type   jacobi2d, @function
    .align  16
jacobi2d:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    sub     $8, %rsp                 # keep stack 16-byte aligned

    mov     %rsi, %rbx               # rbx = n
    mov     %rsi, %rbp
    shl     $3, %rbp                 # rbp = 8*n (row stride in bytes)
    mov     %rdx, %r12               # r12 = src = A
    mov     %rcx, %r13               # r13 = dst = B

.Lt_loop:
    call    .Lkernel                 # src -> dst
    xchg    %r12, %r13               # swap roles
    call    .Lkernel                 # src -> dst
    xchg    %r12, %r13               # restore for next timestep
    dec     %rdi                     # tsteps--
    jnz     .Lt_loop

    add     $8, %rsp
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

#------------------------------------------------------------------------------
# .Lkernel: one full sweep
#   for i = 1 .. n-2:
#     for j = 1 .. n-2:
#       dst[i][j] = 0.2 * (src[i][j] + src[i][j-1] + src[i][j+1]
#                          + src[i+1][j] + src[i-1][j])
#
#   Uses/clobbers: rax, rcx, rdx, rsi, r8-r11, xmm0, ymm0-ymm4.
#   Preserves: rdi, rbx, rbp, r12, r13.
#------------------------------------------------------------------------------
.Lkernel:
    mov     $1, %rsi                 # i = 1
.Li_loop:
    # row pointers for row i of src
    mov     %rsi, %rax
    imul    %rbp, %rax               # i * 8n
    lea     (%r12,%rax), %r8         # r8 = &src[i][0]      (cur)
    mov     %r8, %r9
    sub     %rbp, %r9                # r9 = &src[i-1][0]    (up)
    lea     (%r8,%rbp), %r10         # r10 = &src[i+1][0]   (down)
    mov     %rsi, %r11
    imul    %rbp, %r11
    lea     (%r13,%r11), %r11        # r11 = &dst[i][0]     (out)

    # ------- vector loop: j while j < n-4  (i.e. j+3 <= n-2) -------
    lea     -4(%rbx), %rdx           # rdx = n - 4 (vector limit)
    mov     $1, %rcx                 # j = 1
.Lj_vec:
    cmp     %rdx, %rcx
    jge     .Ltail

    vmovupd (%r8,%rcx,8), %ymm0      # cur[j .. j+3]
    vmovupd -8(%r8,%rcx,8), %ymm1    # cur[j-1 .. j+2]
    vmovupd 8(%r8,%rcx,8), %ymm2     # cur[j+1 .. j+4]
    vmovupd (%r9,%rcx,8), %ymm3      # up[j .. j+3]
    vmovupd (%r10,%rcx,8), %ymm4     # down[j .. j+3]
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    vmulpd  .Lcvec02(%rip), %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%rcx,8)

    add     $4, %rcx
    jmp     .Lj_vec

    # ------- scalar tail: j while j <= n-2 -------
.Ltail:
    lea     -2(%rbx), %rax           # rax = n - 2
.Lj_scalar:
    cmp     %rax, %rcx
    jg      .Lrow_done

    vmovsd  (%r8,%rcx,8), %xmm0
    vaddsd  -8(%r8,%rcx,8), %xmm0, %xmm0
    vaddsd  8(%r8,%rcx,8), %xmm0, %xmm0
    vaddsd  (%r9,%rcx,8), %xmm0, %xmm0
    vaddsd  (%r10,%rcx,8), %xmm0, %xmm0
    vmulsd  .Lcsc02(%rip), %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%rcx,8)

    inc     %rcx
    jmp     .Lj_scalar

.Lrow_done:
    inc     %rsi                     # i++
    lea     -2(%rbx), %rax           # n - 2
    cmp     %rax, %rsi
    jle     .Li_loop                 # loop while i <= n-2

    vzeroupper
    ret

#------------------------------------------------------------------------------
# Constant pool
#------------------------------------------------------------------------------
    .section .rodata
    .align  32
.Lcvec02:
    .double 0.2, 0.2, 0.2, 0.2
.Lcsc02:
    .double 0.2
