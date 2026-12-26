# x86-64 Linux, System V ABI
# void sort8(long n, long *a)
# rdi = n, rsi = a

    .text
    .globl sort8
    .type sort8, @function

sort8:
    # rdi = n (number of elements)
    # rsi = a (pointer to array)
    # n is a positive multiple of 8
    
    # Compute number of blocks
    shr     rdi, 3          # rdi = n / 8
    test    rdi, rdi
    je      .Lsort8_done
    
.Lsort8_loop:
    # Process one block of 8 elements at [rsi]
    # Load 8 long (64-bit) elements
    mov     rax, [rsi]        # v0
    mov     rcx, [rsi+8]      # v1
    mov     rdx, [rsi+16]     # v2
    mov     r9,  [rsi+24]     # v3
    mov     r10, [rsi+32]     # v4
    mov     r11, [rsi+40]     # v5
    mov     r12, [rsi+48]     # v6
    mov     r13, [rsi+56]     # v7
    
    # Apply the sorting network
    # Each step: if a > b, swap a and b
    
    # Step 0: {0, 1} - rax vs rcx
    cmp     rax, rcx
    jle     .Lstep0_done
    xchg    rax, rcx
.Lstep0_done:
    
    # Step 1: {2, 3} - rdx vs r9
    cmp     rdx, r9
    jle     .Lstep1_done
    xchg    rdx, r9
.Lstep1_done:
    
    # Step 2: {4, 5} - r10 vs r11
    cmp     r10, r11
    jle     .Lstep2_done
    xchg    r10, r11
.Lstep2_done:
    
    # Step 3: {6, 7} - r12 vs r13
    cmp     r12, r13
    jle     .Lstep3_done
    xchg    r12, r13
.Lstep3_done:
    
    # Step 4: {0, 2} - rax vs rdx
    cmp     rax, rdx
    jle     .Lstep4_done
    xchg    rax, rdx
.Lstep4_done:
    
    # Step 5: {1, 3} - rcx vs r9
    cmp     rcx, r9
    jle     .Lstep5_done
    xchg    rcx, r9
.Lstep5_done:
    
    # Step 6: {4, 6} - r10 vs r12
    cmp     r10, r12
    jle     .Lstep6_done
    xchg    r10, r12
.Lstep6_done:
    
    # Step 7: {5, 7} - r11 vs r13
    cmp     r11, r13
    jle     .Lstep7_done
    xchg    r11, r13
.Lstep7_done:
    
    # Step 8: {1, 2} - rcx vs rdx
    cmp     rcx, rdx
    jle     .Lstep8_done
    xchg    rcx, rdx
.Lstep8_done:
    
    # Step 9: {5, 6} - r11 vs r12
    cmp     r11, r12
    jle     .Lstep9_done
    xchg    r11, r12
.Lstep9_done:
    
    # Step 10: {0, 4} - rax vs r10
    cmp     rax, r10
    jle     .Lstep10_done
    xchg    rax, r10
.Lstep10_done:
    
    # Step 11: {3, 7} - r9 vs r13
    cmp     r9, r13
    jle     .Lstep11_done
    xchg    r9, r13
.Lstep11_done:
    
    # Step 12: {1, 5} - rcx vs r11
    cmp     rcx, r11
    jle     .Lstep12_done
    xchg    rcx, r11
.Lstep12_done:
    
    # Step 13: {2, 6} - rdx vs r12
    cmp     rdx, r12
    jle     .Lstep13_done
    xchg    rdx, r12
.Lstep13_done:
    
    # Step 14: {1, 4} - rcx vs r10
    cmp     rcx, r10
    jle     .Lstep14_done
    xchg    rcx, r10
.Lstep14_done:
    
    # Step 15: {3, 6} - r9 vs r12
    cmp     r9, r12
    jle     .Lstep15_done
    xchg    r9, r12
.Lstep15_done:
    
    # Step 16: {2, 4} - rdx vs r10
    cmp     rdx, r10
    jle     .Lstep16_done
    xchg    rdx, r10
.Lstep16_done:
    
    # Step 17: {3, 5} - r9 vs r11
    cmp     r9, r11
    jle     .Lstep17_done
    xchg    r9, r11
.Lstep17_done:
    
    # Step 18: {3, 4} - r9 vs r10
    cmp     r9, r10
    jle     .Lstep18_done
    xchg    r9, r10
.Lstep18_done:
    
    # Store results back
    mov     [rsi], rax
    mov     [rsi+8], rcx
    mov     [rsi+16], rdx
    mov     [rsi+24], r9
    mov     [rsi+32], r10
    mov     [rsi+40], r11
    mov     [rsi+48], r12
    mov     [rsi+56], r13
    
    # Next block
    add     rsi, 64
    dec     rdi
    jnz     .Lsort8_loop
    
.Lsort8_done:
    ret
    
    .size sort8, .-sort8
