	.text
	.globl heat3d
	.type heat3d, @function

heat3d:
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %r11
    pushq   %r10
    pushq   %r9
    pushq   %r8
    pushq   %rbp

    # System V ABI: rdi=tsteps, rsi=n, rdx=A, rcx=B
    movq    %rdx, %r12          # r12 = A
    movq    %rcx, %r13          # r13 = B
    movq    %rsi, %r14          # r14 = n
    movq    %rdi, %r8           # r8  = tsteps

    movq    %rsi, %r15
    imulq   %rsi, %r15          # r15 = n*n

    movq    %rsi, %r10
    decq    %r10                # r10 = n-1 (loop bound)

.Ltime_loop:
    # ==================== Phase 1: B = f(A) ====================
    movl    $1, %r9d            # i = 1
.Lp1_i:
    cmpq    %r10, %r9
    jge     .Lp1_i_done

    movl    $1, %r11d           # j = 1
.Lp1_j:
    cmpq    %r10, %r11
    jge     .Lp1_j_done

    # Byte offset for (i, j, 1) = (i*n*n + j*n + 1) * 8
    movq    %r9, %rax
    imulq   %r15, %rax          # i * n*n
    movq    %r11, %rcx
    imulq   %r14, %rcx          # j * n
    addq    %rcx, %rax
    addq    $1, %rax
    salq    $3, %rax            # byte offset

    lea     (%r12, %rax, 1), %rcx   # rcx = &A[i,j,1]
    lea     (%r13, %rax, 1), %rdx   # rdx = &B[i,j,1]

    # Strides in bytes
    movq    %r15, %rax
    salq    $3, %rax            # rax = n*n*8 (i-stride)
    movq    %r14, %rsi
    salq    $3, %rsi            # rsi = n*8 (j-stride)

    # k counter = n-2
    movq    %r14, %rdi
    subq    $2, %rdi

    vmovupd .LC_0125(%rip), %ymm14

.Lp1_vec:
    cmpq    $8, %rdi
    jl      .Lp1_vec_done

    vmovupd -8(%rcx), %ymm0         # A[i,j,k-1 .. k+6]
    vmovupd (%rcx), %ymm1           # A[i,j,k .. k+7]
    vmovupd 8(%rcx), %ymm2          # A[i,j,k+1 .. k+8]

    # &A[i-1,j,k]
    movq    %rcx, %rbp
    subq    %rax, %rbp
    vmovupd (%rbp), %ymm3
    # &A[i+1,j,k]
    leaq    (%rcx, %rax, 1), %rbp
    vmovupd (%rbp), %ymm4
    # &A[i,j-1,k]
    movq    %rcx, %rbp
    subq    %rsi, %rbp
    vmovupd (%rbp), %ymm5
    # &A[i,j+1,k]
    leaq    (%rcx, %rsi, 1), %rbp
    vmovupd (%rbp), %ymm6

    # result = 0.125*(2*center + prev + next + up + down + left + right)
    vaddpd  %ymm1, %ymm1, %ymm7
    vaddpd  %ymm0, %ymm7, %ymm7
    vaddpd  %ymm2, %ymm7, %ymm7
    vaddpd  %ymm3, %ymm7, %ymm7
    vaddpd  %ymm4, %ymm7, %ymm7
    vaddpd  %ymm5, %ymm7, %ymm7
    vaddpd  %ymm6, %ymm7, %ymm7
    vmulpd  %ymm14, %ymm7, %ymm7

    vmovupd %ymm7, (%rdx)

    addq    $64, %rcx
    addq    $64, %rdx
    subq    $8, %rdi
    jmp     .Lp1_vec

.Lp1_vec_done:
    vzeroupper
    testq   %rdi, %rdi
    jz      .Lp1_j_done_next

.Lp1_scalar:
    movsd   -8(%rcx), %xmm0
    movsd   (%rcx), %xmm1
    movsd   8(%rcx), %xmm2
    movq    %rcx, %rbp
    subq    %rax, %rbp
    movsd   (%rbp), %xmm3
    leaq    (%rcx, %rax, 1), %rbp
    movsd   (%rbp), %xmm4
    movq    %rcx, %rbp
    subq    %rsi, %rbp
    movsd   (%rbp), %xmm5
    leaq    (%rcx, %rsi, 1), %rbp
    movsd   (%rbp), %xmm6

    addsd   %xmm1, %xmm1
    addsd   %xmm0, %xmm1
    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    addsd   %xmm4, %xmm1
    addsd   %xmm5, %xmm1
    addsd   %xmm6, %xmm1
    mulsd   .LC_0125(%rip), %xmm1

    movsd   %xmm1, (%rdx)

    addq    $8, %rcx
    addq    $8, %rdx
    decq    %rdi
    jz      .Lp1_j_done_next
    jmp     .Lp1_scalar
.Lp1_j_done_next:

    incq    %r11
    jmp     .Lp1_j_done
.Lp1_j_done:
    incq    %r9
    jmp     .Lp1_i_done
.Lp1_i_done:

    # ==================== Phase 2: A = f(B) ====================
    movl    $1, %r9d
.Lp2_i:
    cmpq    %r10, %r9
    jge     .Lp2_i_done

    movl    $1, %r11d
.Lp2_j:
    cmpq    %r10, %r11
    jge     .Lp2_j_done

    movq    %r9, %rax
    imulq   %r15, %rax
    movq    %r11, %rcx
    imulq   %r14, %rcx
    addq    %rcx, %rax
    addq    $1, %rax
    salq    $3, %rax

    lea     (%r13, %rax, 1), %rcx   # rcx = &B[i,j,1] (source)
    lea     (%r12, %rax, 1), %rdx   # rdx = &A[i,j,1] (dest)

    movq    %r15, %rax
    salq    $3, %rax
    movq    %r14, %rsi
    salq    $3, %rsi

    movq    %r14, %rdi
    subq    $2, %rdi

    vmovupd .LC_0125(%rip), %ymm14

.Lp2_vec:
    cmpq    $8, %rdi
    jl      .Lp2_vec_done

    vmovupd -8(%rcx), %ymm0
    vmovupd (%rcx), %ymm1
    vmovupd 8(%rcx), %ymm2

    movq    %rcx, %rbp
    subq    %rax, %rbp
    vmovupd (%rbp), %ymm3
    leaq    (%rcx, %rax, 1), %rbp
    vmovupd (%rbp), %ymm4
    movq    %rcx, %rbp
    subq    %rsi, %rbp
    vmovupd (%rbp), %ymm5
    leaq    (%rcx, %rsi, 1), %rbp
    vmovupd (%rbp), %ymm6

    vaddpd  %ymm1, %ymm1, %ymm7
    vaddpd  %ymm0, %ymm7, %ymm7
    vaddpd  %ymm2, %ymm7, %ymm7
    vaddpd  %ymm3, %ymm7, %ymm7
    vaddpd  %ymm4, %ymm7, %ymm7
    vaddpd  %ymm5, %ymm7, %ymm7
    vaddpd  %ymm6, %ymm7, %ymm7
    vmulpd  %ymm14, %ymm7, %ymm7

    vmovupd %ymm7, (%rdx)

    addq    $64, %rcx
    addq    $64, %rdx
    subq    $8, %rdi
    jmp     .Lp2_vec

.Lp2_vec_done:
    vzeroupper
    testq   %rdi, %rdi
    jz      .Lp2_j_done_next

.Lp2_scalar:
    movsd   -8(%rcx), %xmm0
    movsd   (%rcx), %xmm1
    movsd   8(%rcx), %xmm2
    movq    %rcx, %rbp
    subq    %rax, %rbp
    movsd   (%rbp), %xmm3
    leaq    (%rcx, %rax, 1), %rbp
    movsd   (%rbp), %xmm4
    movq    %rcx, %rbp
    subq    %rsi, %rbp
    movsd   (%rbp), %xmm5
    leaq    (%rcx, %rsi, 1), %rbp
    movsd   (%rbp), %xmm6

    addsd   %xmm1, %xmm1
    addsd   %xmm0, %xmm1
    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    addsd   %xmm4, %xmm1
    addsd   %xmm5, %xmm1
    addsd   %xmm6, %xmm1
    mulsd   .LC_0125(%rip), %xmm1

    movsd   %xmm1, (%rdx)

    addq    $8, %rcx
    addq    $8, %rdx
    decq    %rdi
    jz      .Lp2_j_done_next
    jmp     .Lp2_scalar
.Lp2_j_done_next:

    incq    %r11
    jmp     .Lp2_j_done
.Lp2_j_done:
    incq    %r9
    jmp     .Lp2_i_done
.Lp2_i_done:

    decq    %r8
    jnz     .Ltime_loop

    vzeroupper
    popq    %rbp
    popq    %r8
    popq    %r9
    popq    %r10
    popq    %r11
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    ret

.size heat3d, .-heat3d

.section .rodata
.align 16
.LC_0125:
    .double 0.125, 0.125, 0.125, 0.125, 0.125, 0.125, 0.125, 0.125

.section .note.GNU-stack
