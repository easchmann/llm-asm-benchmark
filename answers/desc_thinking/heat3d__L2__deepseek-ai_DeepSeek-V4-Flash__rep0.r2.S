    .text
    .globl heat3d
    .type heat3d, @function

heat3d:
    # Arguments:
    #   rdi = tsteps
    #   rsi = n
    #   rdx = A pointer
    #   rcx = B pointer

    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp
    subq    $8, %rsp               # align stack to 16 bytes

    movq    %rdi, %r15             # r15 = tsteps (loop counter)
    movq    %rsi, %rbp             # rbp = n
    movq    %rdx, %r12             # r12 = A base
    movq    %rcx, %r13             # r13 = B base

    # Compute n*n (in r14) and n*n*n (in r11)
    movq    %rbp, %rax
    imulq   %rbp, %rax
    movq    %rax, %r14             # r14 = n*n
    imulq   %rbp, %rax
    movq    %rax, %r11             # r11 = n*n*n

    # Load constant 0.125
    movsd   .Lconst_0125(%rip), %xmm4

    # tsteps loop
.Ltsteps_loop:
    testq   %r15, %r15
    jz      .Ldone

    # Step 1: B = A + 0.125*(Di A + Dj A + Dk A)
    movq    %r12, %r8              # source = A
    movq    %r13, %r9              # dest = B
    call    .Lheat_step

    # Step 2: A = B + 0.125*(Di B + Dj B + Dk B)
    movq    %r13, %r8              # source = B
    movq    %r12, %r9              # dest = A
    call    .Lheat_step

    decq    %r15
    jmp     .Ltsteps_loop

.Ldone:
    addq    $8, %rsp
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size heat3d, .-heat3d

# -------------------------------------------------------------
# .Lheat_step:
#   Compute: dest = src + 0.125*(Di src + Dj src + Dk src)
#   for all interior points (1..n-2)^3
#   Inputs:
#     r8 = source pointer
#     r9 = dest pointer
#     rbp = n
#     r14 = n*n
#     r11 = n*n*n
#     xmm4 = 0.125 constant
#   Uses: rax, rbx, rcx, rdx, rsi, rdi, r10, r11, r12, r13, r14, r15
# -------------------------------------------------------------
.Lheat_step:
    # Save registers we modify (only those that are callee-saved)
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp

    movq    %rbp, %rbx             # rbx = n
    movq    %r14, %r12             # r12 = n*n

    # Loop over i from 1 to n-2
    movq    $1, %r15               # i = 1
.Li_loop:
    cmpq    %rbx, %r15
    jge     .Lstep_done

    # Loop over j from 1 to n-2
    movq    $1, %r14               # j = 1
.Lj_loop:
    cmpq    %rbx, %r14
    jge     .Lnext_i

    # Compute base offset for (i,j,0) = (i*n + j)*n
    movq    %r15, %rax
    imulq   %rbx, %rax
    addq    %r14, %rax
    imulq   %rbx, %rax             # rax = (i*n + j)*n

    # Loop over k from 1 to n-2 (using r13)
    movq    $1, %r13               # k = 1
.Lk_loop:
    cmpq    %rbx, %r13
    jge     .Lnext_j

    # index = (i*n + j)*n + k = rax + k
    movq    %rax, %rcx
    addq    %r13, %rcx             # rcx = index

    # Load src[i,j,k]
    movq    %rcx, %rdx
    shlq    $3, %rdx               # offset in bytes
    movsd   (%r8,%rdx), %xmm0      # xmm0 = value at (i,j,k)

    # Compute Di: src[i+1,j,k] - 2*src[i,j,k] + src[i-1,j,k]
    movq    %rcx, %rsi
    addq    %r12, %rsi             # + n*n
    shlq    $3, %rsi
    movsd   (%r8,%rsi), %xmm1      # src[i+1,j,k]

    movq    %rcx, %rdi
    subq    %r12, %rdi             # - n*n
    shlq    $3, %rdi
    movsd   (%r8,%rdi), %xmm2      # src[i-1,j,k]

    addsd   %xmm1, %xmm2           # xmm2 = src[i-1] + src[i+1]
    movsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1           # 2*src[i]
    subsd   %xmm1, %xmm2           # xmm2 = Di

    # Compute Dj: src[i,j+1,k] - 2*src[i,j,k] + src[i,j-1,k]
    movq    %rcx, %rsi
    addq    %rbx, %rsi             # + n
    shlq    $3, %rsi
    movsd   (%r8,%rsi), %xmm1      # src[i,j+1,k]

    movq    %rcx, %rdi
    subq    %rbx, %rdi             # - n
    shlq    $3, %rdi
    movsd   (%r8,%rdi), %xmm3      # src[i,j-1,k]

    addsd   %xmm1, %xmm3           # src[j-1] + src[j+1]
    movsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    subsd   %xmm1, %xmm3           # xmm3 = Dj

    addsd   %xmm3, %xmm2           # xmm2 = Di + Dj

    # Compute Dk: src[i,j,k+1] - 2*src[i,j,k] + src[i,j,k-1]
    movq    %rcx, %rsi
    incq    %rsi                   # +1
    shlq    $3, %rsi
    movsd   (%r8,%rsi), %xmm1      # src[i,j,k+1]

    movq    %rcx, %rdi
    decq    %rdi                   # -1
    shlq    $3, %rdi
    movsd   (%r8,%rdi), %xmm3      # src[i,j,k-1]

    addsd   %xmm1, %xmm3           # src[k-1] + src[k+1]
    movsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    subsd   %xmm1, %xmm3           # xmm3 = Dk

    addsd   %xmm3, %xmm2           # xmm2 = Di + Dj + Dk

    # Multiply by 0.125 and add to original
    mulsd   %xmm4, %xmm2           # 0.125*(sum)
    addsd   %xmm0, %xmm2           # result = src[i,j,k] + 0.125*sum

    # Store to dest
    movq    %rcx, %rdx
    shlq    $3, %rdx
    movsd   %xmm2, (%r9,%rdx)

    incq    %r13
    jmp     .Lk_loop

.Lnext_j:
    incq    %r14                   # j++
    jmp     .Lj_loop

.Lnext_i:
    incq    %r15                   # i++
    jmp     .Li_loop

.Lstep_done:
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .section .rodata
    .align 8
.Lconst_0125:
    .double 0.125
