.globl histogram

histogram:
    pushq %rbx
    pushq %rbp
    pushq %r12

    # Save original arguments in callee-saved registers
    movq %rdi, %rbx        # n
    movq %rsi, %rbp        # data pointer
    movq %rcx, %r12        # hist pointer

    # --- Zero the histogram ---
    movq %rdx, %r8         # nbins
    movq %r8, %r9
    shrq $2, %r9           # r9 = nbins / 4
    movq %r8, %r10
    andq $3, %r10          # r10 = nbins % 4

    xorl %r11d, %r11d      # offset = 0
.Lzero_loop:
    testq %r9, %r9
    jz .Lzero_rem
    vpxor %ymm0, %ymm0, %ymm0
    vmovdqu %ymm0, (%r12,%r11)
    addq $32, %r11
    decq %r9
    jmp .Lzero_loop

.Lzero_rem:
    testq %r10, %r10
    jz .Lzero_done
    movq $0, (%r12,%r11)
    addq $8, %r11
    decq %r10
    jmp .Lzero_rem

.Lzero_done:

    # --- Main counting ---
    movq %rbx, %rax        # n
    movq %rax, %r8
    shrq $2, %r8           # r8 = n / 4
    movq %rax, %r9
    andq $3, %r9           # r9 = n % 4

    # rbp = data pointer, r12 = hist pointer
    movq %rbp, %rsi        # current data pointer

.Lmain_loop:
    testq %r8, %r8
    jz .Lmain_rem
    vmovdqu %ymm1, (%rsi)
    
    # Extract element 0 (bits 0-63)
    vmovq %xmm1, %rax
    incq (%r12,%rax,8)
    
    # Extract element 1 (bits 64-127)
    vpextrq $1, %xmm1, %rax
    incq (%r12,%rax,8)
    
    # Extract element 2 (bits 128-191)
    vextracti128 $1, %ymm1, %xmm2
    vmovq %xmm2, %rax
    incq (%r12,%rax,8)
    
    # Extract element 3 (bits 192-255)
    vpextrq $1, %xmm2, %rax
    incq (%r12,%rax,8)
    
    addq $32, %rsi
    decq %r8
    jmp .Lmain_loop

.Lmain_rem:
    testq %r9, %r9
    jz .Ldone
    movq (%rsi), %rax
    incq (%r12,%rax,8)
    addq $8, %rsi
    decq %r9
    jmp .Lmain_rem

.Ldone:
    popq %r12
    popq %rbp
    popq %rbx
    ret
