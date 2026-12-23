.globl prefix_sum
.text

prefix_sum:
    pushq %rbx
    pushq %r12
    pushq %r13

    movq %rdi, %rbx          # rbx = n
    movq %rsi, %r13          # r13 = a
    movq %rdx, %r12          # r12 = out

    xorl %ecx, %ecx          # i = 0
    movq %rbx, %rax
    shrq $2, %rax            # rax = n/4 (vector blocks)
    shlq $2, %rax            # rax = 4*(n/4) = elements in vector part
    testq %rax, %rax
    jz   scalar_tail_start

    # vector loop (full 4-element blocks)
vector_loop:
    cmpq %rax, %rcx
    jge  scalar_tail_start

    vmovdqu (%r13,%rcx,8), %ymm0

    # compute within-block prefix sum: ymm1 = [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3]
    vmovdqa %ymm0, %ymm1
    vpsrldq $8, %ymm0, %ymm2
    vpaddq %ymm2, %ymm1, %ymm1
    vpsrldq $8, %ymm1, %ymm2
    vpaddq %ymm2, %ymm1, %ymm1

    # add carry from previous block (if any)
    cmpq $0, %rcx
    je   no_carry
    vmovq %xmm4, %r8
    vmovq %r8, %xmm5
    vpbroadcastq %xmm5, %ymm3
    vpaddq %ymm3, %ymm1, %ymm1
no_carry:

    vmovdqu %ymm1, (%r12,%rcx,8)

    # extract total (last element) for carry
    vextracti128 $1, %ymm1, %xmm2   # high 128 bits -> elements 2,3
    vpextrq $1, %xmm2, %r8          # element 3
    vmovq %r8, %xmm4

    addq $4, %rcx
    jmp  vector_loop

scalar_tail_start:
    cmpq %rbx, %rcx
    jge  done

    movq $0, %rdx            # carry = 0
    testq %rax, %rax
    jz   tail_loop
    vmovq %xmm4, %rdx        # if we had vector blocks, use its carry

tail_loop:
    cmpq %rbx, %rcx
    jge  done
    movq (%r13,%rcx,8), %r8
    addq %r8, %rdx
    movq %rdx, (%r12,%rcx,8)
    incq %rcx
    jmp  tail_loop

done:
    popq %r13
    popq %r12
    popq %rbx
    ret
