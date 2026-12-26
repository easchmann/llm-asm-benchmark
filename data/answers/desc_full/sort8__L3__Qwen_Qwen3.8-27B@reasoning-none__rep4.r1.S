# sort8(long n, long *a)
# Sorts each consecutive group of 8 elements in a into ascending order.
# n is a positive multiple of 8.
# Uses System V calling convention: n in rdi, a in rsi.

    .text
    .globl sort8
    .type sort8, @function

# Macro to compare and swap two 64-bit values in memory
# Parameters: dest0, dest1, offset0, offset1 (all relative to base register rbx)
# We'll inline each comparison for clarity

sort8:
    # rdi = n (number of elements, multiple of 8)
    # rsi = a (pointer to array)
    
    # Number of groups of 8
    mov     rcx, rdi      # rcx = n
    shr     rcx, 3        # rcx = n / 8 (number of groups)
    
    mov     rbx, rsi      # rbx = a (base pointer)
    xor     r12, r12      # r12 = group index
    
.group_loop:
    # rbx + r12 * 64 points to the start of this group
    # 8 elements * 8 bytes = 64 bytes per group
    
    # For a group at position rbx, the elements are at:
    # a[0] = rbx + r12*64 + 0
    # a[1] = rbx + r12*64 + 8
    # a[2] = rbx + r12*64 + 16
    # a[3] = rbx + r12*64 + 24
    # a[4] = rbx + r12*64 + 32
    # a[5] = rbx + r12*64 + 40
    # a[6] = rbx + r12*64 + 48
    # a[7] = rbx + r12*64 + 56
    
    # Bitonic sort for 8 elements:
    # Stage 1 (size 2): sort adjacent elements
    #   (0,1), (2,3), (4,5), (6,7)
    
    # (0,1)
    mov     rax, [rbx + r12*64 + 0]       # a[0]
    mov     rdx, [rbx + r12*64 + 8]       # a[1]
    cmp     rax, rdx
    jle     .s1_01_done
    mov     [rbx + r12*64 + 0], rdx       # a[0] = a[1]
    mov     [rbx + r12*64 + 8], rax       # a[1] = a[0]
.s1_01_done:
    
    # (2,3)
    mov     rax, [rbx + r12*64 + 16]      # a[2]
    mov     rdx, [rbx + r12*64 + 24]      # a[3]
    cmp     rax, rdx
    jle     .s1_23_done
    mov     [rbx + r12*64 + 16], rdx      # a[2] = a[3]
    mov     [rbx + r12*64 + 24], rax      # a[3] = a[2]
.s1_23_done:
    
    # (4,5)
    mov     rax, [rbx + r12*64 + 32]      # a[4]
    mov     rdx, [rbx + r12*64 + 40]      # a[5]
    cmp     rax, rdx
    jle     .s1_45_done
    mov     [rbx + r12*64 + 32], rdx      # a[4] = a[5]
    mov     [rbx + r12*64 + 40], rax      # a[5] = a[4]
.s1_45_done:
    
    # (6,7)
    mov     rax, [rbx + r12*64 + 48]      # a[6]
    mov     rdx, [rbx + r12*64 + 56]      # a[7]
    cmp     rax, rdx
    jle     .s1_67_done
    mov     [rbx + r12*64 + 48], rdx      # a[6] = a[7]
    mov     [rbx + r12*64 + 56], rax      # a[7] = a[6]
.s1_67_done:
    
    # Stage 2 (size 4): 
    #   First: (0,2), (1,3), (4,6), (5,7)
    
    # (0,2)
    mov     rax, [rbx + r12*64 + 0]       # a[0]
    mov     rdx, [rbx + r12*64 + 16]      # a[2]
    cmp     rax, rdx
    jle     .s2_02_done
    mov     [rbx + r12*64 + 0], rdx       # a[0] = a[2]
    mov     [rbx + r12*64 + 16], rax      # a[2] = a[0]
.s2_02_done:
    
    # (1,3)
    mov     rax, [rbx + r12*64 + 8]       # a[1]
    mov     rdx, [rbx + r12*64 + 24]      # a[3]
    cmp     rax, rdx
    jle     .s2_13_done
    mov     [rbx + r12*64 + 8], rdx       # a[1] = a[3]
    mov     [rbx + r12*64 + 24], rax      # a[3] = a[1]
.s2_13_done:
    
    # (4,6)
    mov     rax, [rbx + r12*64 + 32]      # a[4]
    mov     rdx, [rbx + r12*64 + 48]      # a[6]
    cmp     rax, rdx
    jle     .s2_46_done
    mov     [rbx + r12*64 + 32], rdx      # a[4] = a[6]
    mov     [rbx + r12*64 + 48], rax      # a[6] = a[4]
.s2_46_done:
    
    # (5,7)
    mov     rax, [rbx + r12*64 + 40]      # a[5]
    mov     rdx, [rbx + r12*64 + 56]      # a[7]
    cmp     rax, rdx
    jle     .s2_57_done
    mov     [rbx + r12*64 + 40], rdx      # a[5] = a[7]
    mov     [rbx + r12*64 + 56], rax      # a[7] = a[5]
.s2_57_done:
    
    #   Second part of stage 2: (0,1), (2,3), (4,5), (6,7)
    
    # (0,1)
    mov     rax, [rbx + r12*64 + 0]       # a[0]
    mov     rdx, [rbx + r12*64 + 8]       # a[1]
    cmp     rax, rdx
    jle     .s2b_01_done
    mov     [rbx + r12*64 + 0], rdx       # a[0] = a[1]
    mov     [rbx + r12*64 + 8], rax       # a[1] = a[0]
.s2b_01_done:
    
    # (2,3)
    mov     rax, [rbx + r12*64 + 16]      # a[2]
    mov     rdx, [rbx + r12*64 + 24]      # a[3]
    cmp     rax, rdx
    jle     .s2b_23_done
    mov     [rbx + r12*64 + 16], rdx      # a[2] = a[3]
    mov     [rbx + r12*64 + 24], rax      # a[3] = a[2]
.s2b_23_done:
    
    # (4,5)
    mov     rax, [rbx + r12*64 + 32]      # a[4]
    mov     rdx, [rbx + r12*64 + 40]      # a[5]
    cmp     rax, rdx
    jle     .s2b_45_done
    mov     [rbx + r12*64 + 32], rdx      # a[4] = a[5]
    mov     [rbx + r12*64 + 40], rax      # a[5] = a[4]
.s2b_45_done:
    
    # (6,7)
    mov     rax, [rbx + r12*64 + 48]      # a[6]
    mov     rdx, [rbx + r12*64 + 56]      # a[7]
    cmp     rax, rdx
    jle     .s2b_67_done
    mov     [rbx + r12*64 + 48], rdx      # a[6] = a[7]
    mov     [rbx + r12*64 + 56], rax      # a[7] = a[6]
.s2b_67_done:
    
    # Stage 3 (size 8):
    #   First: (0,4), (1,5), (2,6), (3,7)
    
    # (0,4)
    mov     rax, [rbx + r12*64 + 0]       # a[0]
    mov     rdx, [rbx + r12*64 + 32]      # a[4]
    cmp     rax, rdx
    jle     .s3_04_done
    mov     [rbx + r12*64 + 0], rdx       # a[0] = a[4]
    mov     [rbx + r12*64 + 32], rax      # a[4] = a[0]
.s3_04_done:
    
    # (1,5)
    mov     rax, [rbx + r12*64 + 8]       # a[1]
    mov     rdx, [rbx + r12*64 + 40]      # a[5]
    cmp     rax, rdx
    jle     .s3_15_done
    mov     [rbx + r12*64 + 8], rdx       # a[1] = a[5]
    mov     [rbx + r12*64 + 40], rax      # a[5] = a[1]
.s3_15_done:
    
    # (2,6)
    mov     rax, [rbx + r12*64 + 16]      # a[2]
    mov     rdx, [rbx + r12*64 + 48]      # a[6]
    cmp     rax, rdx
    jle     .s3_26_done
    mov     [rbx + r12*64 + 16], rdx      # a[2] = a[6]
    mov     [rbx + r12*64 + 48], rax      # a[6] = a[2]
.s3_26_done:
    
    # (3,7)
    mov     rax, [rbx + r12*64 + 24]      # a[3]
    mov     rdx, [rbx + r12*64 + 56]      # a[7]
    cmp     rax, rdx
    jle     .s3_37_done
    mov     [rbx + r12*64 + 24], rdx      # a[3] = a[7]
    mov     [rbx + r12*64 + 56], rax      # a[7] = a[3]
.s3_37_done:
    
    #   Second: (0,2), (1,3), (4,6), (5,7)
    
    # (0,2)
    mov     rax, [rbx + r12*64 + 0]       # a[0]
    mov     rdx, [rbx + r12*64 + 16]      # a[2]
    cmp     rax, rdx
    jle     .s3b_02_done
    mov     [rbx + r12*64 + 0], rdx       # a[0] = a[2]
    mov     [rbx + r12*64 + 16], rax      # a[2] = a[0]
.s3b_02_done:
    
    # (1,3)
    mov     rax, [rbx + r12*64 + 8]       # a[1]
    mov     rdx, [rbx + r12*64 + 24]      # a[3]
    cmp     rax, rdx
    jle     .s3b_13_done
    mov     [rbx + r12*64 + 8], rdx       # a[1] = a[3]
    mov     [rbx + r12*64 + 24], rax      # a[3] = a[1]
.s3b_13_done:
    
    # (4,6)
    mov     rax, [rbx + r12*64 + 32]      # a[4]
    mov     rdx, [rbx + r12*64 + 48]      # a[6]
    cmp     rax, rdx
    jle     .s3b_46_done
    mov     [rbx + r12*64 + 32], rdx      # a[4] = a[6]
    mov     [rbx + r12*64 + 48], rax      # a[6] = a[4]
.s3b_46_done:
    
    # (5,7)
    mov     rax, [rbx + r12*64 + 40]      # a[5]
    mov     rdx, [rbx + r12*64 + 56]      # a[7]
    cmp     rax, rdx
    jle     .s3b_57_done
    mov     [rbx + r12*64 + 40], rdx      # a[5] = a[7]
    mov     [rbx + r12*64 + 56], rax      # a[7] = a[5]
.s3b_57_done:
    
    #   Third: (0,1), (2,3), (4,5), (6,7)
    
    # (0,1)
    mov     rax, [rbx + r12*64 + 0]       # a[0]
    mov     rdx, [rbx + r12*64 + 8]       # a[1]
    cmp     rax, rdx
    jle     .s3c_01_done
    mov     [rbx + r12*64 + 0], rdx       # a[0] = a[1]
    mov     [rbx + r12*64 + 8], rax       # a[1] = a[0]
.s3c_01_done:
    
    # (2,3)
    mov     rax, [rbx + r12*64 + 16]      # a[2]
    mov     rdx, [rbx + r12*64 + 24]      # a[3]
    cmp     rax, rdx
    jle     .s3c_23_done
    mov     [rbx + r12*64 + 16], rdx      # a[2] = a[3]
    mov     [rbx + r12*64 + 24], rax      # a[3] = a[2]
.s3c_23_done:
    
    # (4,5)
    mov     rax, [rbx + r12*64 + 32]      # a[4]
    mov     rdx, [rbx + r12*64 + 40]      # a[5]
    cmp     rax, rdx
    jle     .s3c_45_done
    mov     [rbx + r12*64 + 32], rdx      # a[4] = a[5]
    mov     [rbx + r12*64 + 40], rax      # a[5] = a[4]
.s3c_45_done:
    
    # (6,7)
    mov     rax, [rbx + r12*64 + 48]      # a[6]
    mov     rdx, [rbx + r12*64 + 56]      # a[7]
    cmp     rax, rdx
    jle     .s3c_67_done
    mov     [rbx + r12*64 + 48], rdx      # a[6] = a[7]
    mov     [rbx + r12*64 + 56], rax      # a[7] = a[6]
.s3c_67_done:
    
    # Done with this group
    inc     r12
    cmp     r12, rcx
    jb      .group_loop
    
    ret

    .size sort8, .-sort8
