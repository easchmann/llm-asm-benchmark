.text
.globl scal

scal:
    # Arguments (System V AMD64 ABI):
    # rdi = n (number of elements)
    # xmm0 = a (scalar, double)
    # rsi = x (pointer to array of doubles)
    
    # Broadcast scalar a to all lanes of ymm0 (4 doubles)
    vbroadcastsd %xmm0, %ymm0
    
    # Initialize loop counter to 0
    xor %rcx, %rcx
    
    # Process 4 elements at a time
.Lloop4:
    lea 4(%rcx), %rax        # rax = i + 4
    cmp %rdi, %rax           # compare with n
    jg .Lloop1               # if i + 4 > n, process remaining elements
    
    # Load 4 doubles from x[i..i+3]
    vmovupd (%rsi,%rcx,8), %ymm1
    # Multiply by broadcasted scalar a
    vmulpd %ymm0, %ymm1, %ymm1
    # Store back to x[i..i+3]
    vmovupd %ymm1, (%rsi,%rcx,8)
    
    add $4, %rcx             # i += 4
    jmp .Lloop4
    
    # Process remaining elements (0-3 elements)
.Lloop1:
    cmp %rcx, %rdi           # compare i with n
    jle .Ldone               # if i >= n, we're done
    
    # Load one double from x[i]
    movsd (%rsi,%rcx,8), %xmm1
    # Multiply by scalar a
    mulsd %xmm0, %xmm1
    # Store back to x[i]
    movsd %xmm1, (%rsi,%rcx,8)
    
    inc %rcx                 # i++
    jmp .Lloop1
    
.Ldone:
    ret
