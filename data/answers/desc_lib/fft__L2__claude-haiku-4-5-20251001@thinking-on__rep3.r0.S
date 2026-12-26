.globl fft
.type fft, @function

fft:
    # rdi = n (size)
    # rsi = tw (twiddle factors)
    # rdx = x (input)
    # rcx = y (output)
    
    cmp $1, %rdi
    jne .Lrecursive_case
    
    # Base case: n == 1
    movsd (%rdx), %xmm0
    movsd 8(%rdx), %xmm1
    movsd %xmm0, (%rcx)
    movsd %xmm1, 8(%rcx)
    ret
    
.Lrecursive_case:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12           # r12 = n
    mov %rsi, %r13           # r13 = tw
    mov %rdx, %r14           # r14 = x
    mov %rcx, %r15           # r15 = y
    
    # Calculate n/2
    mov %r12, %rax
    shr $1, %rax             # rax = n/2
    
    # Allocate temporaries: x_even, x_odd, y_even, y_odd, tw_new
    # Each: (n/2) complex numbers = 8*n bytes (8 bytes per double)
    # tw_new: (n/4) complex = 4*n bytes
    # Total: 8n + 8n + 8n + 8n + 4n = 36n bytes
    mov %r12, %rbx
    imul $36, %rbx
    sub %rbx, %rsp
    
    mov %rsp, %r8            # x_even
    mov %rax, %rbx
    shl $4, %rbx             # 16 * (n/2) bytes = 8n
    lea (%r8, %rbx), %r9     # x_odd
    lea (%r9, %rbx), %r10    # y_even
    lea (%r10, %rbx), %r11   # y_odd
    
    # Calculate address of tw_new
    mov %rax, %rbx
    shl $4, %rbx             # skip 4 blocks of 8n bytes
    lea (%r11, %rbx), %rcx   # tw_new at rsp + 32n
    
    # Copy even-indexed elements: x[0,2,4,...] -> x_even
    xor %rbx, %rbx
.Lcopy_even:
    cmp %rax, %rbx
    jge .Lcopy_even_done
    
    mov %rbx, %rdx
    shl $1, %rdx
    shl $3, %rdx             # offset = 16*rbx
    
    movsd (%r14, %rdx), %xmm0
    movsd 8(%r14, %rdx), %xmm1
    
    mov %rbx, %rsi
    shl $4, %rsi
    movsd %xmm0, (%r8, %rsi)
    movsd %xmm1, 8(%r8, %rsi)
    
    inc %rbx
    jmp .Lcopy_even
.Lcopy_even_done:
    
    # Copy odd-indexed elements: x[1,3,5,...] -> x_odd
    xor %rbx, %rbx
.Lcopy_odd:
    cmp %rax, %rbx
    jge .Lcopy_odd_done
    
    mov %rbx, %rdx
    shl $1, %rdx
    add $1, %rdx
    shl $3, %rdx             # offset = 16*rbx + 8
    
    movsd (%r14, %rdx), %xmm0
    movsd 8(%r14, %rdx), %xmm1
    
    mov %rbx, %rsi
    shl $4, %rsi
    movsd %xmm0, (%r9, %rsi)
    movsd %xmm1, 8(%r9, %rsi)
    
    inc %rbx
    jmp .Lcopy_odd
.Lcopy_odd_done:
    
    # Build tw_new: every 2nd element of tw
    mov %rax, %rbx
    shr $1, %rbx             # rbx = n/4
    xor %rsi, %rsi
.Lcopy_tw:
    cmp %rbx, %rsi
    jge .Lcopy_tw_done
    
    mov %rsi, %rdx
    shl $1, %rdx
    shl $3, %rdx             # offset = 16*rsi in tw
    
    movsd (%r13, %rdx), %xmm0
    movsd 8(%r13, %rdx), %xmm1
    
    mov %rsi, %rdi
    shl $4, %rdi
    movsd %xmm0, (%rcx, %rdi)
    movsd %xmm1, 8(%rcx, %rdi)
    
    inc %rsi
    jmp .Lcopy_tw
.Lcopy_tw_done:
    
    # Recursive calls
    # fft(n/2, tw_new, x_even, y_even)
    mov %rax, %rdi
    mov %rcx, %rsi
    mov %r8, %rdx
    mov %r10, %rcx
    call fft
    
    # fft(n/2, tw_new, x_odd, y_odd)
    mov %rax, %rdi
    mov (%rbp), %rcx          # Recover tw_new pointer
    mov %r9, %rdx
    mov %r11, %rcx
    
    # Need to recover tw_new from stack
    mov %rbp, %rsi
    sub $8, %rsi              # Recover position of tw_new
    mov %rsi, %rsi
    
    # Actually, let me save/restore more carefully
    # The tw_new is at a fixed offset. Let me recalculate.
    # We're at depth in the stack after pushing registers.
    # tw_new = original_rsp + 36n
    # But rsp was modified. Let me track it differently.
    
    # Simpler: compute offset from current rsp
    mov %r12, %rsi
    imul $32, %rsi           # offset to tw_new: 32n
    lea (%rsp, %rsi), %rsi   # pointer to tw_new
    
    mov %rax, %rdi
    mov %r9, %rdx
    mov %r11, %rcx
    call fft
    
    # Combine results using twiddle factors
    # y[k] = y_even[k] + tw[k] * y_odd[k]
    # y[k + n/2] = y_even[k] - tw[k] * y_odd[k]
    
    mov %rax, %rbx           # n/2
    xor %rsi, %rsi           # k = 0
.Lcombine:
    cmp %rbx, %rsi
    jge .Lcombine_done
    
    mov %rsi, %rdi
    shl $4, %rdi             # offset into y_even, y_odd: 16*k
    
    # Load y_even[k] and y_odd[k]
    movsd (%r10, %rdi), %xmm0    # y_even[k].re
    movsd 8(%r10, %rdi), %xmm1   # y_even[k].im
    movsd (%r11, %rdi), %xmm2    # y_odd[k].re
    movsd 8(%r11, %rdi), %xmm3   # y_odd[k].im
    
    # Load tw[k]
    movsd (%r13, %rdi), %xmm4    # tw[k].re
    movsd 8(%r13, %rdi), %xmm5   # tw[k].im
    
    # Complex multiply: tw[k] * y_odd[k]
    # (a + bi) * (c + di) = (ac - bd) + (ad + bc)i
    movsd %xmm4, %xmm6      # tw[k].re -> xmm6
    movsd %xmm5, %xmm7      # tw[k].im -> xmm7
    
    mulsd %xmm2, %xmm6      # tw[k].re * y_odd[k].re
    mulsd %xmm3, %xmm7      # tw[k].im * y_odd[k].im
    subsd %xmm7, %xmm6      # real part: tw[k].re*y_odd[k].re - tw[k].im*y_odd[k].im
    
    movsd %xmm4, %xmm7
    mulsd %xmm3, %xmm7      # tw[k].re * y_odd[k].im
    movsd %xmm5, %xmm8
    mulsd %xmm2, %xmm8      # tw[k].im * y_odd[k].re
    addsd %xmm8, %xmm7      # imag part
    
    # Now xmm6 = product.re, xmm7 = product.im
    
    # y[k] = y_even[k] + product
    movsd %xmm0, %xmm8
    addsd %xmm6, %xmm8      # y[k].re
    movsd %xmm1, %xmm9
    addsd %xmm7, %xmm9      # y[k].im
    
    # y[k + n/2] = y_even[k] - product
    movsd %xmm0, %xmm10
    subsd %xmm6, %xmm10     # y[k+n/2].re
    movsd %xmm1, %xmm11
    subsd %xmm7, %xmm11     # y[k+n/2].im
    
    # Store results
    mov %rsi, %rdi
    shl $4, %rdi
    
    movsd %xmm8, (%r15, %rdi)      # y[k].re
    movsd %xmm9, 8(%r15, %rdi)     # y[k].im
    
    mov %rsi, %rax
    add %rbx, %rax                 # k + n/2
    shl $4, %rax
    
    movsd %xmm10, (%r15, %rax)     # y[k+n/2].re
    movsd %xmm11, 8(%r15, %rax)    # y[k+n/2].im
    
    inc %rsi
    jmp .Lcombine
.Lcombine_done:
    
    # Clean up and return
    mov %rbp, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
