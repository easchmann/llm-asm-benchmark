# heat3d - explicit 3D heat equation, two stencil passes per timestep:
#   B = A + 0.125*(Di+Dj+Dk)   then   A = B + 0.125*(Di+Dj+Dk)
# void heat3d(long tsteps, long n, double *A, double *B)
# rdi=tsteps rsi=n rdx=A rcx=B   (System V, GNU as, AT&T syntax)

    .text
    .p2align 4
    .globl heat3d
    .type heat3d, @function
heat3d:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rsi, %rbx              # rbx = n
    mov %rsi, %rax
    imul %rsi, %rax
    shl $3, %rax                # rax = i-stride bytes = 8*n*n
    mov %rsi, %r8
    shl $3, %r8                 # r8  = j-stride bytes = 8*n
    # rdi = tsteps loop counter
    # rdx/rcx = src/dst base for the current pass (swapped each step)

.Lstep:
    push %rdx                   # save pass bases (nd)
    push %rcx
    add %rax, %rdx              # src i-base for i=1
    add %rax, %rcx              # dst i-base for i=1
    mov %rbx, %r14
    sub $2, %r14                # number of interior i values
.Li:
    mov %rdx, %rsi
    add %rax, %rsi
    sub %r8, %rsi               # rsi = &src[i, n-1, 0]  (j-loop limit)
    lea (%rdx,%r8), %r9
    add $8, %r9                 # r9  = src center ptr -> &src[i, 1, 1]
    lea (%rcx,%r8), %r15
    add $8, %r15                # r15 = dst center ptr -> &dst[i, 1, 1]
.Lj:
    mov %r9, %r12
    sub %r8, %r12               # r12 = &(src[i, j-1, 1])   (jm)
    mov %r9, %r13
    sub %rax, %r13              # r13 = &(src[i-1, j, 1])   (im)
    mov %rbx, %r11
    sub $2, %r11
    shr $2, %r11                # number of full 4-lane blocks
    test %r11, %r11
    jz .Lksc0
.Lkvec:
    vmovupd (%r9), %ymm0            # c
    vaddpd  %ymm0, %ymm0, %ymm7     # 2c
    vmovupd (%r13), %ymm1           # im
    vmovupd (%r13,%rax,2), %ymm2    # ip
    vsubpd  %ymm7, %ymm2, %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2     # Di = (ip - 2c) + im
    vmovupd (%r12), %ymm3           # jm
    vmovupd (%r12,%r8,2), %ymm4     # jp
    vsubpd  %ymm7, %ymm4, %ymm4
    vaddpd  %ymm3, %ymm4, %ymm4     # Dj = (jp - 2c) + jm
    vmovupd -8(%r9), %ymm1          # km
    vmovupd 8(%r9), %ymm5           # kp
    vsubpd  %ymm7, %ymm5, %ymm5
    vaddpd  %ymm1, %ymm5, %ymm5     # Dk = (kp - 2c) + km
    vaddpd  %ymm4, %ymm2, %ymm2     # Di + Dj
    vaddpd  %ymm5, %ymm2, %ymm2     # + Dk
    vmulpd  .Leighth(%rip), %ymm2, %ymm2
    vaddpd  %ymm0, %ymm2, %ymm2     # c + 0.125*(Di+Dj+Dk)
    vmovupd %ymm2, (%r15)
    add $32, %r9
    add $32, %r12
    add $32, %r13
    add $32, %r15
    dec %r11
    jnz .Lkvec
.Lksc0:
    mov %rbx, %rbp
    sub $2, %rbp
    and $3, %rbp                # remainder (n-2) mod 4
    jz .Lrowdone
.Lksc:
    movsd  (%r9), %xmm0             # c
    movapd %xmm0, %xmm7
    addsd  %xmm0, %xmm7             # 2c
    movsd  (%r13), %xmm1            # im
    movsd  (%r13,%rax,2), %xmm2     # ip
    subsd  %xmm7, %xmm2
    addsd  %xmm1, %xmm2             # Di
    movsd  (%r12), %xmm3            # jm
    movsd  (%r12,%r8,2), %xmm4      # jp
    subsd  %xmm7, %xmm4
    addsd  %xmm3, %xmm4             # Dj
    movsd  -8(%r9), %xmm5           # km
    movsd  8(%r9), %xmm6            # kp
    subsd  %xmm7, %xmm6
    addsd  %xmm5, %xmm6             # Dk
    addsd  %xmm4, %xmm2             # Di + Dj
    addsd  %xmm6, %xmm2             # + Dk
    mulsd  .Leighth(%rip), %xmm2
    addsd  %xmm0, %xmm2
    movsd  %xmm2, (%r15)
    add $8, %r9
    add $8, %r12
    add $8, %r13
    add $8, %r15
    dec %rbp
    jnz .Lksc
.Lrowdone:
    add $16, %r9                    # advance to next (j+1) row, k=1
    add $16, %r15
    cmp %rsi, %r9
    jb .Lj
    add %rax, %rdx                  # next i row
    add %rax, %rcx
    dec %r14
    jnz .Li
    pop %rcx                        # restore pass bases
    pop %rdx
    xchg %rdx, %rcx                 # swap roles for next timestep
    dec %rdi
    jnz .Lstep
    vzeroupper
    xor %eax, %eax
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
.Lsize_heat3d:
    .size heat3d, .-heat3d

    .section .rodata
    .align 32
.Leighth:
    .double 0.125, 0.125, 0.125, 0.125
