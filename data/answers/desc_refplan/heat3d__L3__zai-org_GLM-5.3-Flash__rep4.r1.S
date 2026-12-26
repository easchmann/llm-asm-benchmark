# void heat3d(long tsteps, long n, double *A, double *B)
#
# Repeats tsteps times; each iteration consists of two half-steps
# (A -> B, then B -> A).  Each half-step computes, for every interior
# point (1 <= i,j,k <= n-2):
#
#   dst[i][j][k] = src[i][j][k]
#                + 0.125 * ( src[i+1][j][k] - 2*src[i][j][k] + src[i-1][j][k] )
#                + 0.125 * ( src[i][j+1][k] - 2*src[i][j][k] + src[i][j-1][k] )
#                + 0.125 * ( src[i][j][k+1] - 2*src[i][j][k] + src[i][j][k-1] )
#
# Boundary elements of both arrays are never written.
#
# Register usage:
#   rdi = 2 * tsteps (half-step counter)
#   rdx = source base, rcx = destination base (swapped each half-step)
#   rsi = n
#   r15 = 8 * n * n (bytes per i-plane)
#   r8  = i, r9 = j, r10 = k
#   rax = source line (i, j, 0) byte offset within the array
#   rbx = line i-1, rbp = line i+1, r13 = line j-1, r12 = line j+1
#   r14 = destination line (i, j, 0)
#   r11 = vector-loop bound, later n-1 for the scalar part
#   ymm15 = 0.125 broadcast, ymm0-ymm4 temporaries

    .text
    .globl heat3d
    .type  heat3d,@function
heat3d:
    push  %rbx
    push  %rbp
    push  %r12
    push  %r13
    push  %r14
    push  %r15

    # rdi = 2 * tsteps  (number of half-steps)
    add   %rdi, %rdi

    # r15 = 8 * n * n   (bytes per i-plane)
    mov   %rsi, %r15
    imul  %rsi, %r15
    shl   $3, %r15

    # r11 = 1 + ((n - 2) & -4)   (one-past-the-last k of the vector part)
    lea   -2(%rsi), %r11
    and   $-4, %r11
    inc   %r11

    # ymm15 = 0.125 broadcast
    vbroadcastsd .LC125(%rip), %ymm15

.Lhstep:
    # rdx = source base, rcx = destination base (swapped every half-step)

    mov   $1, %r8                     # i = 1
.Li_loop:
    mov   $1, %r9                     # j = 1
.Lj_loop:
    # byte offset of line (i, j, 0) within the array
    mov   %r8, %rax
    imul  %rsi, %rax                  # i * n
    add   %r9, %rax                   # i * n + j
    imul  %rsi, %rax                  # (i * n + j) * n
    shl   $3, %rax                    # * 8 bytes

    lea   (%rax, %r15, 1), %rbp       # line i+1
    mov   %rax, %rbx
    sub   %r15, %rbx                  # line i-1

    mov   %rsi, %r12
    shl   $3, %r12                    # 8 * n
    mov   %rax, %r13
    sub   %r12, %r13                  # line j-1
    lea   (%rax, %r12, 1), %r12       # line j+1

    lea   (%rcx, %rax, 1), %r14       # destination line (i, j, 0)

    # ---- vector part: k = 1 .. r11-1, step 4 ----
    # NOTE: rax (source line offset) must stay intact here and through
    # the scalar part below; the scalar bound therefore goes in r11,
    # which is free once the vector loop has finished with it.
    mov   $1, %r10
.Lv_loop:
    cmp   %r11, %r10
    jge   .Lv_done

    vmovupd (%rax, %r10, 8), %ymm0    # c
    vmovupd (%rbp, %r10, 8), %ymm1    # src[i+1][j][k..k+3]
    vaddpd  %ymm0, %ymm0, %ymm2       # 2*c
    vsubpd  %ymm2, %ymm1, %ymm1
    vaddpd  (%rbx, %r10, 8), %ymm1, %ymm1
    vmulpd  %ymm15, %ymm1, %ymm1      # 0.125 * d_i

    vmovupd (%r12, %r10, 8), %ymm3    # src[i][j+1][k..k+3]
    vaddpd  %ymm0, %ymm0, %ymm2       # 2*c
    vsubpd  %ymm2, %ymm3, %ymm3
    vaddpd  (%r13, %r10, 8), %ymm3, %ymm3
    vmulpd  %ymm15, %ymm3, %ymm3      # 0.125 * d_j

    vmovupd 8(%rax, %r10, 8), %ymm4   # src[i][j][k+1..k+4]
    vaddpd  %ymm0, %ymm0, %ymm2       # 2*c
    vsubpd  %ymm2, %ymm4, %ymm4
    vaddpd  -8(%rax, %r10, 8), %ymm4, %ymm4
    vmulpd  %ymm15, %ymm4, %ymm4      # 0.125 * d_k

    vaddpd  %ymm1, %ymm0, %ymm0       # c + 0.125*d_i
    vaddpd  %ymm3, %ymm0, %ymm0       #    + 0.125*d_j
    vaddpd  %ymm4, %ymm0, %ymm0       #    + 0.125*d_k
    vmovupd %ymm0, (%r14, %r10, 8)

    add   $4, %r10
    jmp   .Lv_loop
.Lv_done:

    # ---- scalar part: k = r10 .. n-2 ----
    # r11 now serves as n - 1 (the vector bound is no longer needed;
    # r10 is already == r11 here, so a fully vectorised line skips
    # this loop immediately).
    mov   %rsi, %r11
    sub   $1, %r11                    # n - 1
.Ls_loop:
    cmp   %r11, %r10
    jge   .Ls_done

    movsd   (%rax, %r10, 8), %xmm0    # c
    movsd   (%rbp, %r10, 8), %xmm1    # src[i+1][j][k]
    movsd   %xmm0, %xmm2
    addsd   %xmm0, %xmm2              # 2*c
    subsd   %xmm2, %xmm1
    addsd   (%rbx, %r10, 8), %xmm1
    mulsd   %xmm15, %xmm1             # 0.125 * d_i

    movsd   (%r12, %r10, 8), %xmm3    # src[i][j+1][k]
    movsd   %xmm0, %xmm2
    addsd   %xmm0, %xmm2              # 2*c
    subsd   %xmm2, %xmm3
    addsd   (%r13, %r10, 8), %xmm3
    mulsd   %xmm15, %xmm3             # 0.125 * d_j

    movsd   8(%rax, %r10, 8), %xmm4   # src[i][j][k+1]
    movsd   %xmm0, %xmm2
    addsd   %xmm0, %xmm2              # 2*c
    subsd   %xmm2, %xmm4
    addsd   -8(%rax, %r10, 8), %xmm4
    mulsd   %xmm15, %xmm4             # 0.125 * d_k

    addsd   %xmm1, %xmm0              # c + 0.125*d_i
    addsd   %xmm3, %xmm0              #    + 0.125*d_j
    addsd   %xmm4, %xmm0              #    + 0.125*d_k
    movsd   %xmm0, (%r14, %r10, 8)

    inc   %r10
    jmp   .Ls_loop
.Ls_done:

    # next j
    inc   %r9
    lea   -1(%rsi), %rax              # n - 1
    cmp   %rax, %r9
    jl    .Lj_loop

    # next i
    inc   %r8
    lea   -1(%rsi), %rax              # n - 1
    cmp   %rax, %r8
    jl    .Li_loop

    # swap source and destination for the next half-step
    xchg  %rdx, %rcx

    dec   %rdi
    jnz   .Lhstep

    pop   %r15
    pop   %r14
    pop   %r13
    pop   %r12
    pop   %rbp
    pop   %rbx
    vzeroupper
    ret

    .section .rodata
    .align 8
.LC125:
    .double 0.125
