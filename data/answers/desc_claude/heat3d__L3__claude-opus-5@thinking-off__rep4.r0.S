    .text
    .globl heat3d
    .type heat3d, @function

#------------------------------------------------------------------
# void heat3d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Repeat tsteps times:
#   sweep(A -> B); sweep(B -> A)
# where sweep(S -> D) sets, for 1<=i,j,k<=n-2:
#   D(i,j,k) = S(i,j,k)
#            + 0.125*(S(i+1,j,k) - 2*S(i,j,k) + S(i-1,j,k))
#            + 0.125*(S(i,j+1,k) - 2*S(i,j,k) + S(i,j-1,k))
#            + 0.125*(S(i,j,k+1) - 2*S(i,j,k) + S(i,j,k-1))
#
# Rearranged for evaluation:
#   D = S + 0.125*( (xm+xp) + (ym+yp) + (zm+zp) - 6*S )
#------------------------------------------------------------------

#  Register map inside the sweep:
#   r8   = tsteps counter
#   r9   = SRC base
#   r10  = DST base
#   r11  = n
#   rbx  = n*n*8   (i stride in bytes)
#   rbp  = n*8     (j stride in bytes)
#   r12  = &SRC(i,j,0)      (centre row)
#   r13  = &DST(i,j,0)
#   r14  = i counter
#   r15  = j counter
#   rax, rcx, rdx, rdi, rsi = scratch

heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    cmpq    $3, %rsi
    jl      .Lret                   # no interior points

    movq    %rdi, %r8               # tsteps
    movq    %rsi, %r11              # n
    movq    %rdx, %rax              # A
    movq    %rcx, %rdx              # B
    movq    %rax, %rcx              # A

    # strides in bytes
    movq    %r11, %rbp
    shlq    $3, %rbp                # n*8
    movq    %r11, %rbx
    imulq   %r11, %rbx
    shlq    $3, %rbx                # n*n*8

    # broadcast constants (preserved across the whole function)
    vbroadcastsd .Lc_eighth(%rip), %ymm13   # 0.125
    vbroadcastsd .Lc_six(%rip), %ymm14      # 6.0

    # rcx = A, rdx = B
.Ltime:
    # ---- sweep A -> B ----
    movq    %rcx, %r9
    movq    %rdx, %r10
    call    .Lsweep
    # ---- sweep B -> A ----
    movq    %rdx, %r9
    movq    %rcx, %r10
    call    .Lsweep

    decq    %r8
    jnz     .Ltime

.Lret:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

#------------------------------------------------------------------
# .Lsweep : internal, reached only by local call above.
#   in:  r9 = SRC, r10 = DST, r11 = n, rbp = n*8, rbx = n*n*8
#   preserves: r8, r9, r10, r11, rbx, rbp, rcx, rdx, ymm13, ymm14
#   clobbers:  rax, rdi, rsi, r12..r15, ymm0-ymm12
#------------------------------------------------------------------
.Lsweep:
    pushq   %rcx
    pushq   %rdx

    movq    $1, %r14                # i = 1
    # centre row pointers for (i=1, j=1)
    # offset = (i*n + j)*n*8 = i*istride + j*jstride
    movq    %rbx, %rax              # 1*istride
    addq    %rbp, %rax              # + 1*jstride
    leaq    (%r9,%rax), %r12        # &SRC(1,1,0)
    leaq    (%r10,%rax), %r13       # &DST(1,1,0)

.Li_loop:
    movq    %r11, %rax
    decq    %rax                    # n-1
    cmpq    %rax, %r14
    jge     .Lsweep_end

    movq    $1, %r15                # j = 1

.Lj_loop:
    movq    %r11, %rax
    decq    %rax
    cmpq    %rax, %r15
    jge     .Lj_end

    #--------------------------------------------------------------
    # inner loop over k = 1 .. n-2
    # rdi = byte offset of current k from row base (= k*8)
    # rsi = byte offset limit for vector part
    #--------------------------------------------------------------
    movq    $8, %rdi                # k = 1 -> offset 8

    # vector limit: last k with k+3 <= n-2  =>  k <= n-5
    # offset limit (exclusive) = (n-4)*8 ; loop while rdi <= (n-5)*8
    movq    %r11, %rsi
    subq    $5, %rsi                # n-5 (may go negative; handled by cmp)
    js      .Lk_tail_only
    shlq    $3, %rsi                # (n-5)*8

.Lk_vec:
    cmpq    %rsi, %rdi
    jg      .Lk_tail

    # centre and k neighbours
    vmovupd (%r12,%rdi), %ymm0              # C
    vmovupd -8(%r12,%rdi), %ymm1            # k-1
    vmovupd 8(%r12,%rdi), %ymm2             # k+1
    vaddpd  %ymm2, %ymm1, %ymm1             # zm+zp

    # j neighbours: row +- jstride
    movq    %r12, %rax
    subq    %rbp, %rax
    vmovupd (%rax,%rdi), %ymm3              # j-1
    movq    %r12, %rax
    addq    %rbp, %rax
    vmovupd (%rax,%rdi), %ymm4              # j+1
    vaddpd  %ymm4, %ymm3, %ymm3             # ym+yp
    vaddpd  %ymm3, %ymm1, %ymm1

    # i neighbours: row +- istride
    movq    %r12, %rax
    subq    %rbx, %rax
    vmovupd (%rax,%rdi), %ymm5              # i-1
    movq    %r12, %rax
    addq    %rbx, %rax
    vmovupd (%rax,%rdi), %ymm6              # i+1
    vaddpd  %ymm6, %ymm5, %ymm5             # xm+xp
    vaddpd  %ymm5, %ymm1, %ymm1             # sum of six neighbours

    # ymm1 = sum6 - 6*C
    vmulpd  %ymm14, %ymm0, %ymm7            # 6*C
    vsubpd  %ymm7, %ymm1, %ymm1
    # result = C + 0.125*that
    vmulpd  %ymm13, %ymm1, %ymm1
    vaddpd  %ymm0, %ymm1, %ymm1

    vmovupd %ymm1, (%r13,%rdi)

    addq    $32, %rdi
    jmp     .Lk_vec

.Lk_tail_only:
.Lk_tail:
    # scalar remainder: while k <= n-2, i.e. offset <= (n-2)*8
    movq    %r11, %rsi
    subq    $2, %rsi
    shlq    $3, %rsi                # (n-2)*8

.Lk_sc:
    cmpq    %rsi, %rdi
    jg      .Lk_done

    vmovsd  (%r12,%rdi), %xmm0              # C
    vmovsd  -8(%r12,%rdi), %xmm1
    vaddsd  8(%r12,%rdi), %xmm1, %xmm1      # zm+zp

    movq    %r12, %rax
    subq    %rbp, %rax
    vmovsd  (%rax,%rdi), %xmm3
    movq    %r12, %rax
    addq    %rbp, %rax
    vaddsd  (%rax,%rdi), %xmm3, %xmm3       # ym+yp
    vaddsd  %xmm3, %xmm1, %xmm1

    movq    %r12, %rax
    subq    %rbx, %rax
    vmovsd  (%rax,%rdi), %xmm5
    movq    %r12, %rax
    addq    %rbx, %rax
    vaddsd  (%rax,%rdi), %xmm5, %xmm5       # xm+xp
    vaddsd  %xmm5, %xmm1, %xmm1

    vmulsd  %xmm14, %xmm0, %xmm7            # 6*C  (low lane of ymm14)
    vsubsd  %xmm7, %xmm1, %xmm1
    vmulsd  %xmm13, %xmm1, %xmm1            # *0.125
    vaddsd  %xmm0, %xmm1, %xmm1

    vmovsd  %xmm1, (%r13,%rdi)

    addq    $8, %rdi
    jmp     .Lk_sc

.Lk_done:
    # next j: advance row pointers by one jstride
    addq    %rbp, %r12
    addq    %rbp, %r13
    incq    %r15
    jmp     .Lj_loop

.Lj_end:
    # We advanced j from 1 to n-2 (n-3 increments past the start of this row
    # block, plus the final one in .Lk_done).  Move to the next i plane and
    # reset j to 1:
    #   current pointer corresponds to (i, n-1); we want (i+1, 1)
    #   delta = istride - (n-2)*jstride
    movq    %r11, %rax
    subq    $2, %rax
    imulq   %rbp, %rax              # (n-2)*jstride
    movq    %rbx, %rdi
    subq    %rax, %rdi              # istride - (n-2)*jstride
    addq    %rdi, %r12
    addq    %rdi, %r13

    incq    %r14
    jmp     .Li_loop

.Lsweep_end:
    popq    %rdx
    popq    %rcx
    ret

    .section .rodata
    .align 32
.Lc_eighth:
    .double 0.125
.Lc_six:
    .double 6.0

    .section .note.GNU-stack,"",@progbits
