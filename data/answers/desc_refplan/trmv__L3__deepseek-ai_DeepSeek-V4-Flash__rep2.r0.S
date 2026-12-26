    .text
    .globl trmv
trmv:
    # Save callee-saved registers if needed (none used here)
    
    # Registers:
    # rdi = n, rsi = L, rdx = x, rcx = y
    # r8 = row index i, r9 = column index j
    # r10 = i+1 (number of used entries in row)
    # r11 = multiple of 4 <= i+1 (vector iteration count)
    # ymm0 = accumulator, ymm1 = temp for load
    # rax = temporary for row length in bytes
    
    xor     %r8, %r8                # i = 0
    
.Lrow_loop:
    cmp     %rdi, %r8               # while i < n
    jge     .Ldone
    
    vxorpd  %ymm0, %ymm0, %ymm0     # clear accumulator
    
    lea     1(%r8), %r10            # r10 = i+1
    mov     %r10, %r11
    and     $-4, %r11               # r11 = (i+1) & ~3, vector count
    
    mov     %rsi, %rax              # save current row ptr
    xor     %r9, %r9                # j = 0
    
    # Vector part: j from 0 to r11-1, step 4
    test    %r11, %r11
    jz      .Lscalar_part
.Lvector_loop:
    # Load L[i][j..j+3] - row pointer already at L + 8*j
    vmovupd (%rsi), %ymm1
    vmulpd  (%rdx), %ymm1, %ymm1    # multiply by x[j..j+3]
    vaddpd  %ymm1, %ymm0, %ymm0
    
    add     $4, %r9                 # j += 4
    add     $32, %rsi               # advance row pointer
    add     $32, %rdx               # advance x pointer
    cmp     %r11, %r9
    jl      .Lvector_loop
    
    # Reduce ymm0 to scalar
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    
.Lscalar_part:
    # Scalar part: j from r11 to i (if r11 <= i)
    cmp     %r10, %r11              # if r11 >= i+1, skip scalar
    jge     .Lstore
    
.Lscalar_loop:
    movsd   (%rsi), %xmm1           # L[i][j]
    mulsd   (%rdx), %xmm1           # * x[j]
    addsd   %xmm1, %xmm0
    add     $8, %rsi
    add     $8, %rdx
    inc     %r9
    cmp     %r10, %r9
    jl      .Lscalar_loop
    
.Lstore:
    movsd   %xmm0, (%rcx)           # y[i] = sum
    add     $8, %rcx                # advance y
    
    # Advance L pointer to next row: current position may have moved;
    # compute from original row pointer + n*8
    mov     %rdi, %rax
    shl     $3, %rax                # n * 8
    add     %rax, %rsi              # row pointer now at start of next row
    
    # Advance x pointer back to start for next row
    mov     %r8, %r9
    inc     %r9                     # i+1
    shl     $3, %r9                 # (i+1)*8
    sub     %r9, %rdx               # move x back to start
    
    inc     %r8                     # i++
    jmp     .Lrow_loop
    
.Ldone:
    vzeroupper
    ret
