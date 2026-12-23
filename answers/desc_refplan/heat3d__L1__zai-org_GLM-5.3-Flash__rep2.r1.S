# void heat3d(long tsteps, long n, double *A, double *B)
# GNU assembler, AT&T syntax, x86-64 System V
# rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Performs 2*tsteps half-steps; in each half-step rdx is the source
# and rcx the destination (they are swapped after each half-step).
# r15 = 8*n*n (i-plane stride)
# Per (i,j) line:
#   rax = source line base        r14 = destination line base
#   rbx = source line (i-1)       rbp = source line (i+1)
#   r12 = source line (j-1)       r13 = source line (j+1)
#   r10 = k index, r11 = loop bound
# ymm15 holds the broadcast constant 0.125.

    .text
    .globl heat3d
    .type  heat3d, @function
heat3d:
    push  %rbx
    push  %rbp
    push  %r12
    push  %r13
    push  %r14
    push  %r15

    vmovsd    .LC0125(%rip), %xmm15
    vbroadcastsd %xmm15, %ymm15          # ymm15 = 0.125 in all lanes

    lea    (%rdi,%rdi), %rdi             # rdi = 2*tsteps half-steps
    mov    %rsi, %r15
    imul   %rsi, %r15
    sal    $3, %r15                      # r15 = 8*n*n

.Lhalf_loop:
    mov    $1, %r8                       # i = 1
.Li_loop:
    mov    $1, %r9                       # j = 1
.Lj_loop:
    # ---- compute line pointers ----
    mov    %r8, %rax
    imul   %rsi, %rax
    add    %r9, %rax
    imul   %rsi, %rax
    sal    $3, %rax
    add    %rdx, %rax                    # rax = src + 8*((i*n + j)*n)
    mov    %r8, %r14
    imul   %rsi, %r14
    add    %r9, %r14
    imul   %rsi, %r14
    sal    $3, %r14
    add    %rcx, %r14                    # r14 = dst + same offset
    mov    %rsi, %r10
    sal    $3, %r10                      # r10 = 8*n
    mov    %rax, %r12
    sub    %r10, %r12                    # r12 = line j-1
    mov    %rax, %r13
    add    %r10, %r13                    # r13 = line j+1
    mov    %rax, %rbx
    sub    %r15, %rbx                    # rbx = line i-1
    mov    %rax, %rbp
    add    %r15, %rbp                    # rbp = line i+1

    # ---- vector loop over k: k in [1, 1 + ((n-2) & -4)), step 4 ----
    mov    %rsi, %r11
    sub    $2, %r11
    and    $-4, %r11
    inc    %r11                          # r11 = vector end
    mov    $1, %r10
    cmp    %r11, %r10
    jae    .Lscalar
.Lvec_loop:
    vmovupd (%rax,%r10,8), %ymm0          # c
    vmovupd (%rbp,%r10,8), %ymm1          # A[i+1][j][k]
    vmovupd (%rbx,%r10,8), %ymm2          # A[i-1][j][k]
    vaddpd  %ymm0, %ymm0, %ymm3           # 2*c
    vmovupd (%r13,%r10,8), %ymm4          # A[i][j+1][k]
    vmovupd (%r12,%r10,8), %ymm5          # A[i][j-1][k]
    vsubpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm2, %ymm1, %ymm1           # d_i
    vsubpd  %ymm3, %ymm4, %ymm4
    vaddpd  %ymm5, %ymm4, %ymm4           # d_j
    vmovupd 8(%rax,%r10,8), %ymm2         # A[i][j][k+1 .. k+4]
    vmovupd -8(%rax,%r10,8), %ymm5        # A[i][j][k-1 .. k+2]
    vsubpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm5, %ymm2, %ymm2           # d_k
    vaddpd  %ymm4, %ymm1, %ymm1
    vaddpd  %ymm2, %ymm1, %ymm1           # d_i + d_j + d_k
    vmulpd  %ymm15, %ymm1, %ymm1          # 0.125 * sum
    vaddpd  %ymm0, %ymm1, %ymm1           # c + 0.125 * sum
    vmovupd %ymm1, (%r14,%r10,8)
    add    $4, %r10
    cmp    %r11, %r10
    jb     .Lvec_loop

    # ---- scalar loop over remaining k: k < n - 1 ----
.Lscalar:
    lea    -1(%rsi), %r11                # r11 = n - 1
    cmp    %r11, %r10
    jae    .Lj_end
.Lscalar_loop:
    vmovsd (%rax,%r10,8), %xmm0           # c
    vmovsd (%rbp,%r10,8), %xmm1           # A[i+1][j][k]
    vmovsd (%rbx,%r10,8), %xmm2           # A[i-1][j][k]
    vaddsd  %xmm0, %xmm0, %xmm3           # 2*c
    vmovsd (%r13,%r10,8), %xmm4           # A[i][j+1][k]
    vmovsd (%r12,%r10,8), %xmm5           # A[i][j-1][k]
    vsubsd  %xmm3, %xmm1, %xmm1
    vaddsd  %xmm2, %xmm1, %xmm1           # d_i
    vsubsd  %xmm3, %xmm4, %xmm4
    vaddsd  %xmm5, %xmm4, %xmm4           # d_j
    vmovsd -8(%rax,%r10,8), %xmm2         # A[i][j][k-1]
    vmovsd 8(%rax,%r10,8), %xmm5          # A[i][j][k+1]
    vsubsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm5, %xmm2, %xmm2           # d_k
    vaddsd  %xmm4, %xmm1, %xmm1
    vaddsd  %xmm2, %xmm1, %xmm1           # d_i + d_j + d_k
    vmulsd  %xmm15, %xmm1, %xmm1          # 0.125 * sum
    vaddsd  %xmm0, %xmm1, %xmm1           # c + 0.125 * sum
    vmovsd  %xmm1, (%r14,%r10,8)
    inc    %r10
    cmp    %r11, %r10
    jb     .Lscalar_loop

    # ---- end of j iteration ----
.Lj_end:
    inc    %r9
    lea    -1(%rsi), %r10                # r10 = n - 1
    cmp    %r10, %r9                     # j < n-1 ?
    jb     .Lj_loop

    # ---- end of i iteration ----
    inc    %r8
    cmp    %r10, %r8                     # i < n-1 ?
    jb     .Li_loop

    # ---- swap source and destination for next half-step ----
    xchg   %rdx, %rcx
    dec    %rdi
    jnz    .Lhalf_loop

    vzeroupper
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbp
    pop    %rbx
    ret
    .size heat3d, . - heat3d

    .section .rodata
    .align 8
.LC0125:
    .double 0.125
