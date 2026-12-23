.globl scal
.text

scal:
    # System V calling convention:
    # rdi = long n
    # xmm0 = double a
    # rsi = double *x
    
    # Save original a in another register
    vmovsd  %xmm0, %xmm1        # keep a safe in xmm1
    
    # Check if we have enough elements to use AVX (4 doubles at a time)
    mov     %rdi, %rcx
    shr     $2, %rcx          # rcx = n / 4 (number of vector iterations)
    
    test    %rcx, %rcx
    jz      .handle_remainder  # if n < 4, go to scalar handling
    
    # Broadcast scalar a to all 4 lanes
    vbroadcastsd %xmm1, %ymm2
    
    # Process 4 elements at a time using AVX
    xor     %rax, %rax        # rax = 0 (index)
    
.Lvector_loop:
    vmulpd   (%rsi,%rax,8), %ymm2, %ymm3
    vmovupd  %ymm3, (%rsi,%rax,8)
    add      $4, %rax
    loop     .Lvector_loop
    
    # Handle remainder (0-3 elements)
    mov     %rdi, %rcx
    and     $3, %rcx          # rcx = n % 4
    jz      .done              # if remainder is 0, done
    
    # Process remainder using scalar with original a
    shl     $3, %rax           # rax = index * 8 (byte offset)
    add     %rsi, %rax         # rax = pointer to start of remainder
    mov     %rcx, %rdx         # rdx = remaining count
    
.Lscalar_loop:
    movsd   (%rax), %xmm0
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, (%rax)
    add     $8, %rax
    dec     %rdx
    jnz     .Lscalar_loop
    jmp     .done
    
.handle_remainder:
    # n < 4: process all elements scalar with original a
    mov     %rdi, %rcx
    mov     %rsi, %rax
    
.Lall_scalar:
    movsd   (%rax), %xmm0
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, (%rax)
    add     $8, %rax
    dec     %rcx
    jnz     .Lall_scalar
    
.done:
    vzeroupper                # Clear upper YMM state (good practice)
    ret
