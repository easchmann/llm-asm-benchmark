    .text
    .globl sort8
    .type sort8, @function

sort8:
    # rdi = n (number of elements, multiple of 8)
    # rsi = a (pointer to array)
    
    # Number of groups of 8
    mov     rcx, rdi          # rcx = n
    shr     rcx, 3            # rcx = n / 8 (number of groups)
    
    lea     rbx, [rsi]        # rbx = a (base pointer)
    xor     r12, r12          # r12 = group index

.group_loop:
    # rbx + r12*64 points to the start of this group
    # 8 elements * 8 bytes = 64 bytes per group
    
    # Bitonic sort for 8 elements:
    # Stage 1 (size 2): sort adjacent elements
    #   (0,1), (2,3), (4,5), (6,7)
    
    # (0,1)
    mov     rax, [rbx + r12*8 + 0]
    mov     rdx, [rbx + r12*8 + 8]
    cmp     rax, rdx
    jle     .s1_01_done
    mov     [rbx + r12*8 + 0], rdx
    mov     [rbx + r12*8 + 8], rax
.s1_01_done:
    
    # (2,3)
    mov     rax, [rbx + r12*8 + 16]
    mov     rdx, [rbx + r12*8 + 24]
    cmp     rax, rdx
    jle     .s1_23_done
    mov     [rbx + r12*8 + 16], rdx
    mov     [rbx + r12*8 + 24], rax
.s1_23_done:
    
    # (4,5)
    mov     rax, [rbx + r12*8 + 32]
    mov     rdx, [rbx + r12*8 + 40]
    cmp     rax, rdx
    jle     .s1_45_done
    mov     [rbx + r12*8 + 32], rdx
    mov     [rbx + r12*8 + 40], rax
.s1_45_done:
    
    # (6,7)
    mov     rax, [rbx + r12*8 + 48]
    mov     rdx, [rbx + r12*8 + 56]
    cmp     rax, rdx
    jle     .s1_67_done
    mov     [rbx + r12*8 + 48], rdx
    mov     [rbx + r12*8 + 56], rax
.s1_67_done:
    
    # Stage 2 (size 4): 
    #   First: (0,2), (1,3), (4,6), (5,7)
    
    # (0,2)
    mov     rax, [rbx + r12*8 + 0]
    mov     rdx, [rbx + r12*8 + 16]
    cmp     rax, rdx
    jle     .s2_02_done
    mov     [rbx + r12*8 + 0], rdx
    mov     [rbx + r12*8 + 16], rax
.s2_02_done:
    
    # (1,3)
    mov     rax, [rbx + r12*8 + 8]
    mov     rdx, [rbx + r12*8 + 24]
    cmp     rax, rdx
    jle     .s2_13_done
    mov     [rbx + r12*8 + 8], rdx
    mov     [rbx + r12*8 + 24], rax
.s2_13_done:
    
    # (4,6)
    mov     rax, [rbx + r12*8 + 32]
    mov     rdx, [rbx + r12*8 + 48]
    cmp     rax, rdx
    jle     .s2_46_done
    mov     [rbx + r12*8 + 32], rdx
    mov     [rbx + r12*8 + 48], rax
.s2_46_done:
    
    # (5,7)
    mov     rax, [rbx + r12*8 + 40]
    mov     rdx, [rbx + r12*8 + 56]
    cmp     rax, rdx
    jle     .s2_57_done
    mov     [rbx + r12*8 + 40], rdx
    mov     [rbx + r12*8 + 56], rax
.s2_57_done:
    
    #   Second part of stage 2: (0,1), (2,3), (4,5), (6,7)
    
    # (0,1)
    mov     rax, [rbx + r12*8 + 0]
    mov     rdx, [rbx + r12*8 + 8]
    cmp     rax, rdx
    jle     .s2b_01_done
    mov     [rbx + r12*8 + 0], rdx
    mov     [rbx + r12*8 + 8], rax
.s2b_01_done:
    
    # (2,3)
    mov     rax, [rbx + r12*8 + 16]
    mov     rdx, [rbx + r12*8 + 24]
    cmp     rax, rdx
    jle     .s2b_23_done
    mov     [rbx + r12*8 + 16], rdx
    mov     [rbx + r12*8 + 24], rax
.s2b_23_done:
    
    # (4,5)
    mov     rax, [rbx + r12*8 + 32]
    mov     rdx, [rbx + r12*8 + 40]
    cmp     rax, rdx
    jle     .s2b_45_done
    mov     [rbx + r12*8 + 32], rdx
    mov     [rbx + r12*8 + 40], rax
.s2b_45_done:
    
    # (6,7)
    mov     rax, [rbx + r12*8 + 48]
    mov     rdx, [rbx + r12*8 + 56]
    cmp     rax, rdx
    jle     .s2b_67_done
    mov     [rbx + r12*8 + 48], rdx
    mov     [rbx + r12*8 + 56], rax
.s2b_67_done:
    
    # Stage 3 (size 8):
    #   First: (0,4), (1,5), (2,6), (3,7)
    
    # (0,4)
    mov     rax, [rbx + r12*8 + 0]
    mov     rdx, [rbx + r12*8 + 32]
    cmp     rax, rdx
    jle     .s3_04_done
    mov     [rbx + r12*8 + 0], rdx
    mov     [rbx + r12*8 + 32], rax
.s3_04_done:
    
    # (1,5)
    mov     rax, [rbx + r12*8 + 8]
    mov     rdx, [rbx + r12*8 + 40]
    cmp     rax, rdx
    jle     .s3_15_done
    mov     [rbx + r12*8 + 8], rdx
    mov     [rbx + r12*8 + 40], rax
.s3_15_done:
    
    # (2,6)
    mov     rax, [rbx + r12*8 + 16]
    mov     rdx, [rbx + r12*8 + 48]
    cmp     rax, rdx
    jle     .s3_26_done
    mov     [rbx + r12*8 + 16], rdx
    mov     [rbx + r12*8 + 48], rax
.s3_26_done:
    
    # (3,7)
    mov     rax, [rbx + r12*8 + 24]
    mov     rdx, [rbx + r12*8 + 56]
    cmp     rax, rdx
    jle     .s3_37_done
    mov     [rbx + r12*8 + 24], rdx
    mov     [rbx + r12*8 + 56], rax
.s3_37_done:
    
    #   Second: (0,2), (1,3), (4,6), (5,7)
    
    # (0,2)
    mov     rax, [rbx + r12*8 + 0]
    mov     rdx, [rbx + r12*8 + 16]
    cmp     rax, rdx
    jle     .s3b_02_done
    mov     [rbx + r12*8 + 0], rdx
    mov     [rbx + r12*8 + 16], rax
.s3b_02_done:
    
    # (1,3)
    mov     rax, [rbx + r12*8 + 8]
    mov     rdx, [rbx + r12*8 + 24]
    cmp     rax, rdx
    jle     .s3b_13_done
    mov     [rbx + r12*8 + 8], rdx
    mov     [rbx + r12*8 + 24], rax
.s3b_13_done:
    
    # (4,6)
    mov     rax, [rbx + r12*8 + 32]
    mov     rdx, [rbx + r12*8 + 48]
    cmp     rax, rdx
    jle     .s3b_46_done
    mov     [rbx + r12*8 + 32], rdx
    mov     [rbx + r12*8 + 48], rax
.s3b_46_done:
    
    # (5,7)
    mov     rax, [rbx + r12*8 + 40]
    mov     rdx, [rbx + r12*8 + 56]
    cmp     rax, rdx
    jle     .s3b_57_done
    mov     [rbx + r12*8 + 40], rdx
    mov     [rbx + r12*8 + 56], rax
.s3b_57_done:
    
    #   Third: (0,1), (2,3), (4,5), (6,7)
    
    # (0,1)
    mov     rax, [rbx + r12*8 + 0]
    mov     rdx, [rbx + r12*8 + 8]
    cmp     rax, rdx
    jle     .s3c_01_done
    mov     [rbx + r12*8 + 0], rdx
    mov     [rbx + r12*8 + 8], rax
.s3c_01_done:
    
    # (2,3)
    mov     rax, [rbx + r12*8 + 16]
    mov     rdx, [rbx + r12*8 + 24]
    cmp     rax, rdx
    jle     .s3c_23_done
    mov     [rbx + r12*8 + 16], rdx
    mov     [rbx + r12*8 + 24], rax
.s3c_23_done:
    
    # (4,5)
    mov     rax, [rbx + r12*8 + 32]
    mov     rdx, [rbx + r12*8 + 40]
    cmp     rax, rdx
    jle     .s3c_45_done
    mov     [rbx + r12*8 + 32], rdx
    mov     [rbx + r12*8 + 40], rax
.s3c_45_done:
    
    # (6,7)
    mov     rax, [rbx + r12*8 + 48]
    mov     rdx, [rbx + r12*8 + 56]
    cmp     rax, rdx
    jle     .s3c_67_done
    mov     [rbx + r12*8 + 48], rdx
    mov     [rbx + r12*8 + 56], rax
.s3c_67_done:
    
    # Done with this group
    inc     r12
    cmp     r12, rcx
    jb      .group_loop
    
    ret

    .size sort8, .-sort8
