.globl heat3d
.text

heat3d:
    pushq rbp
    movq rbp, rsp
    pushq rbx
    pushq r12
    pushq r13
    pushq r14
    pushq r15
    
    movq r12, rdi            # r12 = tsteps
    movq r13, rsi            # r13 = n
    movq r14, rdx            # r14 = A
    movq r15, rcx            # r15 = B
    
    movq rbx, r13
    imulq rbx, r13           # rbx = n*n
    
    cmpq r12, $0
    jle .done
    
    xorq r8, r8              # timestep counter
    
.tstep_loop:
    cmpq r8, r12
    jge .done
    
    # A -> B update
    movq r9, $1              # i
.i_loop_ab:
    cmpq r9, r13
    jge .swap_arrays
    
    movq r10, $1              # j
.j_loop_ab:
    cmpq r10, r13
    jge .i_inc_ab
    
    movq r11, $1              # k
.k_loop_ab:
    cmpq r11, r13
    jge .j_inc_ab
    
    # Compute index: (i*n + j)*n + k
    movq rax, r9
    imulq rax, r13
    addq rax, r10
    imulq rax, r13
    addq rax, r11
    
    # Load A[i,j,k]
    movsd (r14, rax, 8), %xmm0
    
    # Compute stencil sum
    pxor %xmm1, %xmm1         # sum = 0
    
    # D_i component: A[i+1,j,k] - 2*A[i,j,k] + A[i-1,j,k]
    movq rdx, r9
    addq rdx, $1
    imulq rdx, r13
    addq rdx, r10
    imulq rdx, r13
    addq rdx, r11
    movsd (r14, rdx, 8), %xmm2
    
    movq rdx, r9
    subq rdx, $1
    imulq rdx, r13
    addq rdx, r10
    imulq rdx, r13
    addq rdx, r11
    movsd (r14, rdx, 8), %xmm3
    
    subsd %xmm0, %xmm2
    subsd %xmm0, %xmm3
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    
    # D_j component: A[i,j+1,k] - 2*A[i,j,k] + A[i,j-1,k]
    movq rdx, r9
    imulq rdx, r13
    movq rcx, r10
    addq rcx, $1
    addq rdx, rcx
    imulq rdx, r13
    addq rdx, r11
    movsd (r14, rdx, 8), %xmm2
    
    movq rdx, r9
    imulq rdx, r13
    movq rcx, r10
    subq rcx, $1
    addq rdx, rcx
    imulq rdx, r13
    addq rdx, r11
    movsd (r14, rdx, 8), %xmm3
    
    subsd %xmm0, %xmm2
    subsd %xmm0, %xmm3
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    
    # D_k component: A[i,j,k+1] - 2*A[i,j,k] + A[i,j,k-1]
    movq rdx, r9
    imulq rdx, r13
    addq rdx, r10
    imulq rdx, r13
    movq rcx, r11
    addq rcx, $1
    addq rdx, rcx
    movsd (r14, rdx, 8), %xmm2
    
    movq rdx, r9
    imulq rdx, r13
    addq rdx, r10
    imulq rdx, r13
    movq rcx, r11
    subq rcx, $1
    addq rdx, rcx
    movsd (r14, rdx, 8), %xmm3
    
    subsd %xmm0, %xmm2
    subsd %xmm0, %xmm3
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    
    # B[i,j,k] = A[i,j,k] + 0.125 * sum
    movsd .const_0125(%rip), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    movq rax, r9
    imulq rax, r13
    addq rax, r10
    imulq rax, r13
    addq rax, r11
    movsd %xmm0, (r15, rax, 8)
    
    addq r11, $1
    jmp .k_loop_ab
    
.j_inc_ab:
    addq r10, $1
    jmp .j_loop_ab
    
.i_inc_ab:
    addq r9, $1
    jmp .i_loop_ab
    
.swap_arrays:
    movq rax, r14
    movq r14, r15
    movq r15, rax
    
    addq r8, $1
    jmp .tstep_loop
    
.done:
    popq r15
    popq r14
    popq r13
    popq r12
    popq rbx
    popq rbp
    retq

.section .rodata
.align 8
.const_0125:
    .double 0.125
