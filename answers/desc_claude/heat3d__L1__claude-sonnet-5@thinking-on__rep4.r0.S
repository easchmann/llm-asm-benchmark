# heat3d: 3D heat stencil update, tsteps iterations, alternating A->B and B->A.
# void heat3d(long tsteps, long n, double *A, double *B)
#
# Layout: element (i,j,k) at index (i*n+j)*n+k  (last index fastest).
#
# Register plan (inside the main loop body):
#   r12 = A, r13 = B, r8 = SI = n*n*8 (byte stride for i), r9 = SJ = n*8
#   (byte stride for j), rbx = n-2 (last valid interior index), r15 = tsteps
#   For each "pass" (src -> dst):
#     r11 = dst_base - src_base   (constant address offset for this pass)
#     r10 = rowI   = src_base + i*SI               (updated each i step)
#     rsi = rowIJ  = rowI + j*SJ                    (updated each j step)
#     rax = centerSrc = rowIJ + k*8                 (updated each k step)
#     rcx = i, rdx = j, r14 = k   (loop counters)
#   rdi, rbp used as scratch temporaries for the "minus" neighbor addresses.

.section .rodata
.align 8
six_const:
    .double 6.0
eighth_const:
    .double 0.125

.text
.globl heat3d
.type heat3d,@function
heat3d:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # args: rdi=tsteps, rsi=n, rdx=A, rcx=B
    movq %rdi, %r15          # tsteps
    movq %rdx, %r12           # A
    movq %rcx, %r13            # B

    leaq -2(%rsi), %rbx          # nm2 = n-2
    movq %rsi, %r9
    shlq $3, %r9                   # SJ = n*8
    movq %rsi, %r8
    imulq %rsi, %r8                 # r8 = n*n
    shlq $3, %r8                     # SI = n*n*8

    movsd six_const(%rip), %xmm14
    movsd eighth_const(%rip), %xmm15

tsteps_loop:
    testq %r15, %r15
    jle done

    # ================= Pass 1: A -> B =================
    movq %r13, %r11
    subq %r12, %r11               # diff = B - A
    movq %r12, %r10
    addq %r8, %r10                 # rowI = A + SI  (i=1)
    movq $1, %rcx
pass1_i_top:
    cmpq %rbx, %rcx
    jg pass1_i_end
    movq %r10, %rsi
    addq %r9, %rsi                   # rowIJ = rowI + SJ (j=1)
    movq $1, %rdx
pass1_j_top:
    cmpq %rbx, %rdx
    jg pass1_j_end
    movq %rsi, %rax
    addq $8, %rax                      # centerSrc = rowIJ + 8 (k=1)
    movq $1, %r14
pass1_k_top:
    cmpq %rbx, %r14
    jg pass1_k_end

    movsd (%rax), %xmm0                # center
    movsd (%rax,%r8,1), %xmm1          # i_plus
    movq %rax, %rdi
    subq %r8, %rdi
    movsd (%rdi), %xmm2                # i_minus
    movsd (%rax,%r9,1), %xmm3          # j_plus
    movq %rax, %rbp
    subq %r9, %rbp
    movsd (%rbp), %xmm4                # j_minus
    movsd 8(%rax), %xmm5               # k_plus
    movsd -8(%rax), %xmm6              # k_minus

    addsd %xmm2, %xmm1
    addsd %xmm4, %xmm3
    addsd %xmm6, %xmm5
    addsd %xmm3, %xmm1
    addsd %xmm5, %xmm1                 # sum of 6 neighbors

    movsd %xmm0, %xmm7
    mulsd %xmm14, %xmm7                # 6*center
    subsd %xmm7, %xmm1                 # neighbors - 6*center
    mulsd %xmm15, %xmm1                # *0.125
    addsd %xmm1, %xmm0                 # result

    movsd %xmm0, (%rax,%r11,1)         # store to B

    addq $8, %rax
    incq %r14
    jmp pass1_k_top
pass1_k_end:
    addq %r9, %rsi
    incq %rdx
    jmp pass1_j_top
pass1_j_end:
    addq %r8, %r10
    incq %rcx
    jmp pass1_i_top
pass1_i_end:

    # ================= Pass 2: B -> A =================
    movq %r12, %r11
    subq %r13, %r11               # diff = A - B
    movq %r13, %r10
    addq %r8, %r10                 # rowI = B + SI (i=1)
    movq $1, %rcx
pass2_i_top:
    cmpq %rbx, %rcx
    jg pass2_i_end
    movq %r10, %rsi
    addq %r9, %rsi                   # rowIJ = rowI + SJ (j=1)
    movq $1, %rdx
pass2_j_top:
    cmpq %rbx, %rdx
    jg pass2_j_end
    movq %rsi, %rax
    addq $8, %rax                      # centerSrc = rowIJ + 8 (k=1)
    movq $1, %r14
pass2_k_top:
    cmpq %rbx, %r14
    jg pass2_k_end

    movsd (%rax), %xmm0                # center
    movsd (%rax,%r8,1), %xmm1          # i_plus
    movq %rax, %rdi
    subq %r8, %rdi
    movsd (%rdi), %xmm2                # i_minus
    movsd (%rax,%r9,1), %xmm3          # j_plus
    movq %rax, %rbp
    subq %r9, %rbp
    movsd (%rbp), %xmm4                # j_minus
    movsd 8(%rax), %xmm5               # k_plus
    movsd -8(%rax), %xmm6              # k_minus

    addsd %xmm2, %xmm1
    addsd %xmm4, %xmm3
    addsd %xmm6, %xmm5
    addsd %xmm3, %xmm1
    addsd %xmm5, %xmm1                 # sum of 6 neighbors

    movsd %xmm0, %xmm7
    mulsd %xmm14, %xmm7                # 6*center
    subsd %xmm7, %xmm1                 # neighbors - 6*center
    mulsd %xmm15, %xmm1                # *0.125
    addsd %xmm1, %xmm0                 # result

    movsd %xmm0, (%rax,%r11,1)         # store to A

    addq $8, %rax
    incq %r14
    jmp pass2_k_top
pass2_k_end:
    addq %r9, %rsi
    incq %rdx
    jmp pass2_j_top
pass2_j_end:
    addq %r8, %r10
    incq %rcx
    jmp pass2_i_top
pass2_i_end:

    decq %r15
    jmp tsteps_loop

done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.size heat3d, .-heat3d
