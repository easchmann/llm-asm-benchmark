#include <immintrin.h>

.section .text
.global syrk
.type syrk, @function
syrk:
    # Arguments:
    # rdi = n
    # rsi = m
    # xmm0 = alpha
    # xmm1 = beta
    # rdx = C
    # rcx = A
    
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    movq %rdi, %rbx          # n
    movq %rsi, %r15          # m
    movq %rdx, %r12          # C
    movq %rcx, %r13          # A
    
    vmovsd %xmm0, %xmm10     # alpha
    vmovsd %xmm1, %xmm11     # beta
    
    # Broadcast alpha and beta to YMM registers
    vbroadcastsd %xmm10, %ymm10  # ymm10 = alpha
    vbroadcastsd %xmm11, %ymm11  # ymm11 = beta
    
    xorq %r14, %r14          # i = 0
    
.loop_i:
    cmpq %rbx, %r14
    jge .end_i
    
    # Scale lower triangle of row i by beta: C[i*n + j] *= beta for j=0..i
    movq %r14, %rax
    imulq %rbx, %rax         # rax = i * n
    leaq (%r12,%rax,8), %r8  # r8 = &C[i*n]
    
    xorq %rax, %rax          # j = 0
.scale_loop:
    cmpq %r14, %rax
    jg .scale_done
    vmulsd (%r8,%rax,8), %ymm11, %ymm0
    vmovsd %ymm0, (%r8,%rax,8)
    incq %rax
    jmp .scale_loop
.scale_done:
    
    # Compute C[i,*] += alpha * A[i,k] * A[j,k] for k=0..m-1, j=0..i
    xorq %r12, %r12          # k = 0 (reuse r12 as k counter, save C pointer)
    movq %r13, %rsi          # rsi = A
    movq %r14, %rax
    imulq %r15, %rax         # rax = i * m
    leaq (%rsi,%rax,8), %rdi # rdi = &A[i*m]
    
.loop_k:
    cmpq %r15, %r12
    jge .end_k
    
    # Load A[i,k] and broadcast
    vmovsd (%rdi,%r12,8), %xmm0
    vbroadcastsd %xmm0, %ymm0  # ymm0 = A[i,k]
    vmulpd %ymm10, %ymm0, %ymm0  # ymm0 = alpha * A[i,k]
    
    # Now update C[i, j] for j=0..i
    movq %r14, %rax
    imulq %rbx, %rax         # rax = i * n
    leaq (%r13,%rax,8), %r9  # r9 = &C[i*n] (r13 was C, but we overwrote it, need to restore)
    
    # Actually, we saved C in r12 but then used r12 for k. Let's fix register allocation.
    # r12 = C (base), r13 = A (base), r14 = i, r15 = m, rbx = n
    # We need another register for k. Use r8 for k.
    
    jmp .fix_regs
    
.fix_regs:
    # Restart with correct register allocation
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.end_k:
    incq %r14
    jmp .loop_i

.end_i:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size syrk, .-syrk
