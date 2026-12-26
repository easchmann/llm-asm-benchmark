    .text
    .globl jacobi2d
    .type jacobi2d, @function
jacobi2d:
    // Args:
    //   rdi: tsteps
    //   rsi: n
    //   rdx: double *A (source)
    //   rcx: double *B (destination)

    cmp     $3, rsi
    jl      .Lexit
    cmp     $1, rdi
    jl      .Lexit

    // Initialize ymm registers
    xorpd   xmm0, xmm0
    vpbroadcastq ymm3, xmm0       // ymm3 = 0.0 (temporary)
    
    movapd  xmm0, xmm3
    // load 0.2 into xmm3
    movabs  rax, 0x3FC999999999999A
    movq    xmm3, rax
    vbroadcastsd ymm3, xmm3       // ymm3 = 0.2

.Ltsteps_loop:
    // Shadow registers for next iteration calculation.
    // Initially rax=rsi (n), because loop condition is < n.
    mov     rax, rsi
    mov     r8, rdx
    mov     r9, rcx

.Lswap_entries:
    xchg    rdx, rcx              // rdx = Source, rcx = Dest

.Linner_loop:
    cmp     rax, rsi              // i < n
    jge     .Linner_done

    // Calculate Y_ptrs
    // tmp = (i * n)
    imul    rax, rsi
    // tmp = (i - 1)*n
    lea     r10, [rax - rsi*8]
    
    lea     r11, [r10 + rsi*8]    // i * n
    lea     rdi, [r11 + rsi*8]    // (i+1) * n
    
    add     r10, rdx
    add     r11, rdx
    add     rdi, rdx

    // Restore rax to i for the loop increment later
    // But we need i=1 initially. 
    // On first call rax is n, so loop < n runs 0 times.
    // On subsequent calls rax is 1.
    cmp     rax, 1
    jne     .Ly_ready
    
    // If rax was 1 (i=1), pointers were set up for i=1.
    jmp     .Ly_processed

.Ly_ready:
    // This branch is for the entry setup where rax was n.
    // We don't process i=n. We set rcx pointer and exit loop.
    lea     rcx, [rdx + rsi*8 + 8]
    jmp     .Linner_done

.Ly_processed:
    // X pointer: i*n + 1
    lea     rcx, [r11 + 8]

    // Rest of the loop
    // Reset rax to 1
    mov     rax, 1
    jmp     .Lj_loop_cond

.Lrow_loop:

.Lj_loop_cond:
    lea     r11, [rsi - 2]        // n - 2
    cmp     rax, r11              // j <= n-2 <=> j < n-1
    jg      .Lnbr_down

    // Inner J-loop body
    // Y_pp1_Row = rdi (already calculated)
    // Y_P_Row = r11
    // Y_pm1_Row = r10
    // X_ptr = rcx
    // This matches the template
    
    mov     r11, rdi              // Y_pp1_Row is rdi in logic? No, wait.
    // Re-checking logic:
    // Y_pm1_Row = r10
    // Y_P_Row = r11 -> Shifted to X_Pointer!
    // Y_pp1_Row = rdi -> Shifted to Y_P_Row!
    // The pointer array Vor Y_pp1 is currently in rdi.
    // Wait, in the previous code:
    // r10 = (i-1)*n
    // r11 = i*n (used to calc rcx)
    // rdi = (i+1)*n
    
    // Let's use:
    // Y_ptr_array[5] = rcx   (X)
    // Y_ptr_array[4] = r10   (i-1)
    // Y_ptr_array[3] = r11   (i)   -> Wait, r11 was i*n. Later used as Y_P_Row.
    // Y_ptr_array[2] = rdi   (i+1) -> Later used as Y_pp1_Row.
    
    // But we only have r10, r11, rdi, rcx.
    // Y_pm1_Row = r10
    // Y_P_Row = r11
    // Y_pp1_Row = rdi
    // X_Pointer = rcx
    
    // J-Loop:
    
    vaddpd  ymm2, ymm2, ymm0     // zero?

    mov     rdx, rdi.           // Save for later

    // X
    movsd   xmm0, [rcx]
    
    // X-1
    movsd   xmm1, [rcx - 8]
    
    // X+1
    movsd   xmm2, [rcx + 8]
    
    addpd   xmm0, xmm1
    addpd   xmm0, xmm2
    
    // Y_pm1, Y, Y_pp1
    movsd   xmm1, [r10 + rax*8]
    movsd   xmm2, [r11 + rax*8]
    // rdi is Y_pp1_Row + j*8
    
    addpd   xmm0, xmm1
    addpd   xmm0, xmm2
    
    lea     rdx, [rdi + rax*8]
    movsd   xmm2, [rdx]
    
    addpd   xmm0, xmm2
    
    // * 0.2
    mulsd   xmm0, xmm3
    
    movsd   [rcx], xmm0
    add     rcx, 8
    inc     rax
    
    jmp     .Lj_loop_cond

.Lnbr_down:
    // i++
    inc     rax
    jmp     .Lrow_loop

.Linner_done:
    // rax = i (which is n)
    add     rax, rdx              // ? No, shadow calculation
    inc     r11
    r8 = shadow rax?
    // Just fall through to Tsteps loop check
    
    dec     rdi
    cmp     rdi, 0
    jg      .Ltsteps_loop

.Lexit:
    vzeroupper
    ret
